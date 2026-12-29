import AppKit
import SwiftUI

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}

@MainActor
final class GentlePanel: NSObject, NSWindowDelegate {
    private var panel: GentleNoticePanel?
    private var displayID: CGDirectDisplayID?
    private var response: (@MainActor (String?) -> Void)?
    private var timeout: Task<Void, Never>?

    isolated deinit {
        close()
    }

    @discardableResult
    func show(
        _ proposal: Proposal,
        on displayID: CGDirectDisplayID,
        respond: @escaping @MainActor (String?) -> Void
    ) -> Bool {
        guard panel == nil,
              proposal.action == .ask || proposal.action == .remind,
              proposal.assessment != .onGoal,
              proposal.action != .remind || proposal.assessment == .offGoal,
              let message = proposal.message?.trimmingCharacters(in: .whitespacesAndNewlines),
              !message.isEmpty,
              let screen = Self.screen(for: displayID)
        else { return false }

        let available = screen.visibleFrame.insetBy(dx: 16, dy: 16)
        guard available.width >= 280, available.height >= 268 else { return false }
        let width = min(380, available.width)
        let font = NSFont.preferredFont(forTextStyle: .body)
        let textHeight = ceil((message as NSString).boundingRect(
            with: NSSize(width: width - 36, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        ).height) + 4
        let messageHeight = min(textHeight, 150, available.height - 220)

        let window = GentleNoticePanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // A queued view update from a closed session must not affect its replacement.
        let isCurrent = { @MainActor [weak self, weak window] in
            guard let window else { return false }
            return self?.panel === window
        }
        let dismiss = { @MainActor [weak self] in
            if isCurrent() { self?.finish(nil) }
        }
        window.title = "OpenNag"
        window.setAccessibilityLabel(
            proposal.action == .ask ? "OpenNag check-in" : "OpenNag gentle reminder"
        )
        window.level = .floating
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.isExcludedFromWindowsMenu = true
        window.isMovable = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.sharingType = .none
        window.animationBehavior = .utilityWindow
        window.dismiss = dismiss
        window.delegate = self

        panel = window
        self.displayID = displayID
        let content = GentleNoticeView(
            message: message,
            isQuestion: proposal.action == .ask,
            width: width,
            messageHeight: messageHeight,
            font: font,
            dismiss: dismiss,
            beginReply: { [weak self] in
                if isCurrent() { self?.beginReply() }
            },
            send: { [weak self] text in
                if isCurrent() { self?.send(text) }
            },
            resize: { [weak self] size in
                if isCurrent() { self?.resize(to: size) }
            }
        )
        let hostingView = GentleHostingView(rootView: content)
        window.contentView = hostingView
        guard position(window, size: hostingView.fittingSize, on: screen) else {
            close()
            return false
        }

        // Ordering a nonactivating panel must not make it key or activate the app.
        window.orderFrontRegardless()
        guard panel === window, window.isVisible,
              window.screen?.displayID == displayID
        else {
            close()
            return false
        }
        assert(!window.isKeyWindow && !window.isMainWindow, "A notice must not steal focus.")
        response = respond
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(displayConfigurationChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        timeout = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .seconds(20))
            } catch {
                return
            }
            guard !Task.isCancelled, isCurrent() else { return }
            self?.finish(nil)
        }
        return true
    }

    /// Invalidates the presentation without reporting a dismissal to the session.
    func close() {
        timeout?.cancel()
        timeout = nil
        response = nil
        displayID = nil
        NotificationCenter.default.removeObserver(
            self, name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        let window = panel
        panel = nil
        window?.delegate = nil
        window?.dismiss = nil
        window?.close()
    }

    private func finish(_ text: String?) {
        let callback = response
        close()
        callback?(text)
    }

    private func beginReply() {
        guard let panel else { return }
        // An explicit reply owns its lifetime, including while another app is in front.
        timeout?.cancel()
        timeout = nil
        panel.allowsKeyboardFocus = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.makeKey()
    }

    private func send(_ text: String) {
        let reply = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reply.isEmpty else { return }
        finish(reply)
    }

    private func resize(to size: CGSize) {
        guard let panel, let displayID else { return }
        guard let screen = Self.screen(for: displayID),
              position(panel, size: size, on: screen)
        else {
            finish(nil)
            return
        }
    }

    @objc private func displayConfigurationChanged() {
        guard let panel else { return }
        resize(to: panel.frame.size)
    }

    private func position(_ window: NSWindow, size: CGSize, on screen: NSScreen) -> Bool {
        let available = screen.visibleFrame.insetBy(dx: 16, dy: 16)
        guard size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0,
              size.width <= available.width, size.height <= available.height
        else { return false }
        let frame = NSRect(
            x: available.maxX - size.width,
            y: available.maxY - size.height,
            width: size.width,
            height: size.height
        )
        if window.frame != frame {
            window.setFrame(frame, display: window.isVisible)
        }
        assert(screen.visibleFrame.contains(window.frame), "Keep the notice on its selected display.")
        return true
    }

    private static func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        guard CGDisplayIsOnline(displayID) != 0,
              CGDisplayIsActive(displayID) != 0,
              CGDisplayIsAsleep(displayID) == 0
        else { return nil }
        return NSScreen.screens.first { $0.displayID == displayID }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === panel else { return }
        panel = nil
        finish(nil)
    }
}

@MainActor
private final class GentleNoticePanel: NSPanel {
    var allowsKeyboardFocus = false
    var dismiss: (@MainActor () -> Void)?

    override var canBecomeKey: Bool { allowsKeyboardFocus }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        dismiss?()
    }
}

@MainActor
private final class GentleHostingView: NSHostingView<GentleNoticeView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
private struct GentleNoticeView: View {
    let message: String
    let isQuestion: Bool
    let width: CGFloat
    let messageHeight: CGFloat
    let font: NSFont
    let dismiss: @MainActor () -> Void
    let beginReply: @MainActor () -> Void
    let send: @MainActor (String) -> Void
    let resize: @MainActor (CGSize) -> Void

    @State private var isReplying = false
    @State private var reply = ""
    @FocusState private var replyFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "bell.badge")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.teal)
                    .frame(width: 36, height: 36)
                    .background(.teal.opacity(0.12), in: .rect(cornerRadius: 11))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("OpenNag").font(.headline)
                    Text(isQuestion ? "A quick check-in" : "A gentle reminder")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss without replying")
                .help("Dismiss without replying")
            }
            ScrollView {
                Text(message)
                    .font(Font(font))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(height: messageHeight)
            .scrollBounceBehavior(.basedOnSize)

            if isReplying {
                TextField("Your reply (optional)", text: $reply, axis: .vertical)
                    .font(.body)
                    .textFieldStyle(.plain)
                    .lineLimit(2...3)
                    .padding(10)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(.teal.opacity(replyFocused ? 0.65 : 0.2), lineWidth: 1)
                    }
                    .focused($replyFocused)
                    .accessibilityLabel("Optional reply to OpenNag")
                    .task {
                        // The nonactivating panel needs its field editor attached first.
                        await Task.yield()
                        replyFocused = true
                    }
            }

            HStack {
                Button("Not now", action: dismiss)
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityHint("Dismiss without sending a reply")
                Spacer(minLength: 8)
                if isReplying {
                    Button("Send reply", systemImage: "arrow.up") { send(reply) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .help("Send reply (⌘Return)")
                } else {
                    Button("Reply…", systemImage: "bubble.left") {
                        beginReply()
                        isReplying = true
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityHint("Write an optional reply without switching apps")
                }
            }
        }
        .padding(18)
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .background(.regularMaterial, in: .rect(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
        }
        .tint(.teal)
        .controlSize(.regular)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { resize($0) }
        .accessibilityElement(children: .contain)
    }
}
