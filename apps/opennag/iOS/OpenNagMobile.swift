import PhotosUI
import SwiftUI

@main
struct OpenNagMobile: App {
    var body: some Scene {
        WindowGroup { Home() }
    }
}

private let pine = Color(red: 0.04, green: 0.38, blue: 0.34)

private struct Home: View {
    @State private var session = Session()
    @State private var selection: [PhotosPickerItem] = []
    @State private var key = ""
    @State private var editing = false
    @Environment(\.scenePhase) private var phase

    private var isPilot: Bool {
        #if DEBUG && targetEnvironment(simulator)
        ProcessInfo.processInfo.environment["OPENNAG_SAMPLE_ENDPOINT"] != nil
        #else
        false
        #endif
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Image(systemName: "bell.badge.fill")
                            .font(.title2).foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(pine.gradient, in: .rect(cornerRadius: 14))
                        Text("OpenNag").font(.title.bold())
                        Spacer()
                        Label("Gentle", systemImage: "leaf.fill")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.teal)
                    }
                    if !session.active && !session.testingGPT {
                        Picker("Source", selection: $session.source) {
                            Text("Sample").tag(Session.Source.sample)
                            Text("My screenshots").tag(Session.Source.photos)
                            #if canImport(ScreenCaptureKit)
                            Text("Live").tag(Session.Source.live)
                            #endif
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: session.source) { reset() }
                    }
                    if let proposal = session.proposal {
                        reminder(proposal, reply: $session.reply, respond: session.respond)
                    }
                    #if canImport(ScreenCaptureKit)
                    if let live = session.live {
                        if let value = live.proposal {
                            reminder(value, reply: $session.liveReply, respond: live.respond)
                        }
                        liveStatus(live)
                    }
                    #endif
                    if !session.isLive && !session.status.isEmpty && session.proposal == nil {
                        HStack {
                            if session.reviewing { ProgressView() }
                            Text(session.status).font(.subheadline).accessibilityIdentifier("status")
                        }
                    }
                    #if canImport(ScreenCaptureKit)
                    if session.isLive && !session.active && !session.testingGPT {
                        liveSetup
                        Label("Cloud review · OpenAI", systemImage: "cloud").font(.headline)
                    }
                    #endif
                    commitment
                    #if DEBUG && canImport(ScreenCaptureKit)
                    if let pilot = session.pilot, !session.active {
                        pilotSetup(pilot)
                    }
                    #endif
                    if !session.isLive && !session.testingGPT { timeline }
                    if !session.active && !session.testingGPT {
                        if session.source != .sample {
                            if session.isLive && !session.settings.isValid {
                                Text("Save a commitment to enable cloud sharing. Live reviews also require an OpenAI API key.")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            } else {
                                provider
                            }
                        } else {
                            Label(isPilot ? "GPT pilot · Only the four sample screens go to the Mac test runner."
                                          : "Offline preview · A scripted example, with no screen access or uploads.",
                                  systemImage: isPilot ? "cloud" : "lock.shield")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: 560)
                .padding(22)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .safeAreaInset(edge: .bottom) { controls }
            .scrollDismissesKeyboard(.interactively)
            .sheet(isPresented: $editing) { EditGoal(session: session) }
        }
        .tint(.teal)
        .task(id: selection) {
            guard !selection.isEmpty else { return }
            session.clear("Loading screenshots…")
            do {
                let images = try await Timeline.load(selection)
                try Task.checkCancellation()
                session.images = images
                session.status = images.count < 2 ? "Choose at least two screenshots." : ""
            } catch {
                if !Task.isCancelled { session.status = "Couldn’t read the images. Try another selection." }
            }
        }
        .onChange(of: phase) {
            #if canImport(ScreenCaptureKit)
            if session.live != nil { return }
            #endif
            if phase == .background {
                // Keep the last local test result when leaving the idle Live page.
                reset(session.isLive ? session.status : "Paused · session data cleared")
            }
        }
        #if canImport(ScreenCaptureKit)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            session.live?.setBackground(true)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            session.live?.setBackground(false)
        }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            reset(session.isLive && !session.active ? session.status : "Device locked · session ended")
        }
        .task {
            #if DEBUG && canImport(ScreenCaptureKit)
            if let pilot = session.pilot {
                session.source = .live
                pilot.listen()
            }
            #endif
            if isPilot { session.start(key: "") }
        }
    }

    private var commitment: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(session.source == .sample ? "Sample commitment" : "Your commitment", systemImage: "scope")
                    .font(.subheadline.weight(.medium))
                Spacer()
                if session.source != .sample && !session.active && !session.testingGPT {
                    Button("Edit") { editing = true }.tint(.white)
                }
            }.foregroundStyle(.white.opacity(0.85))
            Text(session.commitment.goal.isEmpty ? "What would you like help with?" : session.commitment.goal)
                .font(.title3.weight(.semibold)).lineSpacing(3)
            if !session.commitment.exceptions.isEmpty {
                Divider().overlay(.white.opacity(0.2))
                Label(session.commitment.exceptions, systemImage: "checkmark.circle")
                    .font(.subheadline)
            }
        }
        .padding(20)
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [pine, Color(red: 0.04, green: 0.25, blue: 0.26)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 24))
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Visual timeline").font(.headline)
                Spacer()
                Text("Replay").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            if session.usePhotos {
                if !session.active {
                    PhotosPicker(selection: $selection, maxSelectionCount: 4, selectionBehavior: .ordered,
                                 matching: .images) {
                        Label("Choose 2–4 images, oldest first", systemImage: "photo.on.rectangle.angled")
                    }
                    Text("Timing is simulated. Only selected images are reviewed, never your live display.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                HStack {
                    ForEach(session.images.indices, id: \.self) { index in
                        if let image = UIImage(data: session.images[index]) {
                            Image(uiImage: image).resizable().scaledToFit()
                                .frame(maxHeight: 125).clipShape(.rect(cornerRadius: 8))
                                .accessibilityLabel("Screenshot \(index + 1)")
                        }
                    }
                }
            } else {
                ForEach(SamplePage.pages.indices, id: \.self) { index in
                    let page = SamplePage.pages[index]
                    HStack(spacing: 12) {
                        Image(systemName: page.symbol).foregroundStyle(.white)
                            .frame(width: 34, height: 34).background(page.color.gradient, in: .rect(cornerRadius: 10))
                        Text(page.title).font(.subheadline.weight(.medium))
                        Spacer()
                        Text(index == 3 ? "Now" : "\(Int(-Timeline.offsets[index]))s ago")
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
    }

    #if canImport(ScreenCaptureKit)
    #if DEBUG
    private func pilotSetup(_ pilot: DevicePilot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("GPT 真机测试 · 90 秒", systemImage: "cable.connector").font(.headline)
            Text(pilot.message).foregroundStyle(.secondary)
            Text("授权后先打开「计算器」，做几道算式。收到通知后点开，发送快捷回复，再切换到「时钟」运行秒表直到测试结束。")
            Text("最多 8 次判断，每次最多 4 张后台全屏截图（可能含私人通知）、相对时间、测试目标及回复，经 USB 发送到 Mac，再用 GPT 订阅推理。Mac 临时图片会删除，OpenCode 归档和服务商可能保留内容。")
                .font(.footnote).foregroundStyle(.secondary)
            if pilot.ready {
                Toggle("同意本次全屏图像及回复经 Mac 发给 GPT", isOn: $session.consent)
                Button("开始 GPT 测试") { session.startDevicePilot() }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(!session.consent)
            }
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
    }
    #endif

    private var liveSetup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Local screen test", systemImage: "iphone.gen3").font(.headline)
            Text("Share the entire display, then switch apps for one minute. OpenNag counts frames without saving or uploading them.")
            Button("Test locally · 60s") {
                key = ""
                session.startLiveTest()
            }.buttonStyle(.borderedProminent).controlSize(.large)
            Text("No commitment, API key or cloud sharing required.").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
    }

    private func liveStatus(_ live: LiveMonitor) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(session.testingGPT ? "USB · GPT-6.1 Sol · 90s" : live.localTest ? "Local test · no uploads" : "Full display · \(VisionClient.model)",
                  systemImage: "record.circle").font(.headline)
            Text(live.status)
            Text("\(live.frames) frames · \(live.backgroundFrames) in background · \(live.reviews) reviews")
                .monospacedDigit().foregroundStyle(.secondary)
            if !live.localTest {
                Text(live.reviewSummary).font(.footnote).monospacedDigit()
                Text("Reviews run while OpenNag is in the background. Return here to reply, pause or stop.")
                    .font(.footnote)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
    }
    #endif

    private var provider: some View {
        VStack(alignment: .leading, spacing: 12) {
            if session.isLive {
                Text("Other apps and private notifications may appear in full-screen images. Stop here or with the system sharing control.")
                Toggle("Observe only · reviews without reminders", isOn: $session.settings.observeOnly)
                    .onChange(of: session.settings.observeOnly) { session.consent = false }
            }
            Label("OpenAI · \(VisionClient.model)", systemImage: "cloud").font(.headline)
            SecureField("API key or leave blank for Keychain", text: $key)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .onChange(of: key) { if !session.active { session.consent = false } }
            Button("Forget saved key") {
                do {
                    try APIKey.remove()
                    key = ""
                    session.consent = false
                    session.status = "Saved key removed."
                } catch { session.status = "Couldn’t access Keychain." }
            }
            Text(session.isLive
                 ? "Every 10 seconds in the background, including Observe only, OpenNag may send up to four full-screen images, relative times, your commitment, exceptions, recent reminders and replies to api.openai.com."
                 : "Reviews send selected images, replay times, commitment, exceptions and replies to api.openai.com. Replies request another review.")
                .font(.footnote).foregroundStyle(.secondary)
            Text("API charges apply. Abuse logs may be kept for 30 days. [Data policy](https://platform.openai.com/docs/guides/your-data)")
                .font(.footnote).foregroundStyle(.secondary)
            Toggle("Allow sharing for this session", isOn: $session.consent)
                .disabled(!session.settings.isValid || (session.usePhotos && session.images.count < 2))
                .onChange(of: session.consent) {
                    if session.consent { session.status = "" }
                }
        }
    }

    private func reminder(_ proposal: Proposal, reply: Binding<String>, respond: @escaping (Bool) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(proposal.action == .ask ? "A quick check-in" : "A gentle reminder", systemImage: "bell.badge")
                .font(.headline)
            Text(proposal.message ?? "").accessibilityIdentifier("reminder")
            if session.testingGPT {
                Button("快捷回复：我回去看秒表了") {
                    reply.wrappedValue = "我回去看秒表了"
                    respond(true)
                }
                .buttonStyle(.borderedProminent)
            }
            if !isPilot {
                TextField("Reply or correct me", text: reply, axis: .vertical)
                    .lineLimit(1...3).textFieldStyle(.roundedBorder)
            }
            HStack {
                Button("Dismiss") { respond(false) }
                Spacer()
                if !isPilot {
                    Button("Send reply") { respond(true) }
                        .buttonStyle(.borderedProminent)
                        .disabled(reply.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
    }

    private var controls: some View {
        VStack(spacing: 6) {
            if session.isLive && !session.active {
                if !session.status.isEmpty {
                    Text(session.status).font(.subheadline).accessibilityIdentifier("status")
                } else if !session.testingGPT && session.settings.isValid && !session.consent {
                    Text("Turn on “Allow sharing for this session” to start.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if session.active {
                HStack {
                    Button("Pause") { reset("Paused · session data cleared") }.buttonStyle(.bordered)
                    Button("Stop") { reset("Session ended") }.buttonStyle(.borderedProminent)
                }
            } else if session.testingGPT {
                EmptyView()
            } else if session.isLive && !session.settings.isValid {
                Button("Set commitment for cloud review") { editing = true }
                    .buttonStyle(.bordered)
            } else {
                Button {
                    session.start(key: key)
                    if session.active { key = "" }
                } label: {
                    Label(session.isLive ? "Start live review" : session.usePhotos ? "Review screenshots" : isPilot ? "Run GPT pilot" : "Play sample",
                          systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).disabled(!session.canReview)
            }
        }
        .tint(pine).controlSize(.large)
        .padding(.horizontal, 22).padding(.vertical, 10)
        .frame(maxWidth: 560).background(.regularMaterial)
    }

    private func reset(_ message: String = "") {
        key = ""
        selection = []
        session.clear(message)
    }
}

private struct EditGoal: View {
    let session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Settings()
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Commitment") {
                    TextField("What should I notice?", text: $draft.commitment.goal, axis: .vertical)
                }
                Section("Exceptions") {
                    TextField("What’s allowed?", text: $draft.commitment.exceptions, axis: .vertical)
                }
                if failed { Text("Couldn’t save this commitment.") }
            }
            .navigationTitle("Your commitment")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            try draft.save()
                            session.settings = draft
                            session.consent = false
                            dismiss()
                        } catch { failed = true }
                    }.disabled(!draft.isValid)
                }
            }
            .onAppear { draft = session.settings }
        }
    }
}
