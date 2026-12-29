import SwiftUI

@main
struct OpenNagApp: App {
    @State private var session = Supervision()

    var body: some Scene {
        Window("OpenNag", id: "setup") {
            SetupView(session: session)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    session.stop()
                }
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)

        MenuBarExtra {
            StatusMenu(session: session)
        } label: {
            Image(systemName: session.active ? "bell.badge.fill" : "bell")
                .accessibilityLabel("OpenNag: \(session.phase.rawValue)")
            if session.active { Text(session.phase.rawValue) }
        }
    }
}

private struct StatusMenu: View {
    let session: Supervision
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text("OpenNag · \(session.phase.rawValue)")
        if session.active {
            Text(session.displayName)
            Text(session.detail)
            Button("Pause") { session.stop(paused: true) }
        } else if !session.notice.isEmpty {
            Text(session.notice)
        }
        if session.phase != .idle {
            Button("Stop") { session.stop() }
        }
        Divider()
        Button(session.phase == .paused ? "Resume…" : "Session settings…") {
            openWindow(id: "setup")
            NSApp.activate()
        }
        Button("Quit OpenNag") {
            session.stop()
            NSApp.terminate(nil)
        }.keyboardShortcut("q")
    }
}
