import SwiftUI

struct SetupView: View {
    @Bindable var session: Supervision
    @State private var key = ""
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "bell.badge.fill")
                    .font(.largeTitle).foregroundStyle(.teal)
                VStack(alignment: .leading, spacing: 3) {
                    Text("OpenNag").font(.title.bold())
                    Text("Gentle · Questions and reminders only").foregroundStyle(.secondary)
                }
                Spacer()
                if !session.active {
                    Button("Preview reminder") { session.preview() }
                        .help("Try a sample reminder without capturing or sending anything.")
                }
            }
            Divider()
            if session.active {
                liveControls
            } else {
                setup
            }
        }
        .padding(24)
        .frame(width: 530)
        .tint(.teal)
        .onDisappear {
            key = ""
            if session.phase == .ready || session.phase == .picking { session.stop() }
        }
    }

    private var setup: some View {
        Group {
            VStack(alignment: .leading, spacing: 8) {
                Text("What would you like help with?").font(.headline)
                TextField("Remind me if I drift from studying into entertainment.",
                          text: $session.settings.commitment.goal, axis: .vertical)
                    .lineLimit(2...3)
                    .accessibilityLabel("Commitment")
                TextField("Exceptions, like tutorials or research (optional)",
                          text: $session.settings.commitment.exceptions, axis: .vertical)
                    .lineLimit(1...2)
                    .accessibilityLabel("Exceptions")
                if session.settings.commitment.goal.count > 1000 || session.settings.commitment.exceptions.count > 1000 {
                    Text("Limit each field to 1,000 characters.").foregroundStyle(.red)
                }
            }.textFieldStyle(.roundedBorder)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(session.displayName, systemImage: "display").lineLimit(1)
                    Spacer()
                    if session.phase == .picking {
                        Button("Cancel selection") { session.stop() }
                    } else {
                        Button("Test locally · 60s") {
                            Task { await session.testCapture() }
                        }
                        .disabled(session.phase != .ready)
                        Button(session.display == nil ? "Choose display…" : "Change display…") {
                            Task { await session.pick() }
                        }
                    }
                }
                Text("Screen Recording access lets OpenNag exclude its own windows. Test locally counts frames without saving or uploading them.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Label("OpenAI · \(VisionClient.model)", systemImage: "cloud")
                        .font(.headline)
                    HStack {
                        SecureField("OpenAI API key · leave blank to use saved key", text: Binding(
                            get: { key },
                            set: { key = $0; session.consent = false }
                        ))
                            .textFieldStyle(.roundedBorder)
                        Button("Forget key") {
                            do {
                                try APIKey.remove()
                                key = ""
                                session.consent = false
                                session.notice = "Saved API key removed."
                            } catch {
                                session.notice = "Couldn’t remove the key from Keychain."
                            }
                        }
                    }
                    Text("Every 10 seconds, OpenNag can send up to four screenshots of the entire display, relative times, your goal, exceptions, recent reminders and replies to api.openai.com. This can include private messages and notifications. API usage is billed by OpenAI.")
                    Text("Storage is off for model responses. OpenAI may retain abuse monitoring logs for up to 30 days by default.")
                    Link("OpenAI data policy", destination: URL(string: "https://platform.openai.com/docs/guides/your-data")!)
                    Toggle("Allow sending screenshots and context for this session", isOn: $session.consent)
                        .font(.body.weight(.medium))
                        .disabled(session.display == nil || !session.settings.isValid)
                }
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(8)
            }
            Toggle("Observe only · run reviews without showing reminders", isOn: $session.settings.observeOnly)
            if !session.notice.isEmpty {
                Text(session.notice).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Save settings") { _ = save() }
                    .disabled(!session.settings.isValid)
                Spacer()
                Button("Start watching") {
                    guard session.canStart, save() else { return }
                    do {
                        guard let saved = try APIKey.read(), !saved.isEmpty else {
                            session.notice = "Enter an OpenAI API key first."
                            return
                        }
                        Task {
                            await session.start(apiKey: saved)
                            if session.phase == .watching { dismissWindow(id: "setup") }
                        }
                    } catch {
                        session.notice = "Couldn’t read the API key from Keychain."
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!session.canStart)
            }
        }
    }

    private var liveControls: some View {
        Group {
            Label("\(session.phase.rawValue) · \(session.displayName)", systemImage: "display")
                .font(.headline)
            if session.phase == .testing {
                Text("Capture stops after 60 seconds. Images stay in memory on this Mac. No model calls.")
            } else {
                Text(session.settings.commitment.goal).lineLimit(3)
                if session.settings.observeOnly { Text("Observation only · reminders hidden") }
            }
            Text(session.detail).foregroundStyle(.secondary)
            Text("Stop to edit your commitment, display or sharing permission.")
            HStack {
                Button("Pause") { session.stop(paused: true) }
                Spacer()
                Button("Stop sharing") { session.stop() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func save() -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.utf8.count <= 512, trimmed.utf8.allSatisfy({ (33...126).contains($0) }) else {
            session.notice = "Check the API key for spaces or invalid characters."
            return false
        }
        do {
            if !trimmed.isEmpty {
                try APIKey.save(trimmed)
                key = ""
            }
            try session.settings.save()
            session.notice = "Settings saved on this Mac."
            return true
        } catch {
            session.notice = "Couldn’t save settings. Check Keychain access and try again."
            return false
        }
    }
}
