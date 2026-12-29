import AppKit
import Observation

@MainActor
protocol DisplaySource: AnyObject {
    func pick() async throws -> CGDirectDisplayID
    func start(on displayID: CGDirectDisplayID,
               onFrame: @escaping @MainActor (Frame) -> Void,
               onLoss: @escaping @MainActor () -> Void) async throws
    func stop()
}

extension DisplayCapture: DisplaySource {}

@MainActor @Observable
final class Supervision {
    enum Phase: String {
        case idle = "Off", picking = "Choosing display", ready = "Ready", starting = "Starting"
        case watching = "Watching", paused = "Paused", testing = "Local test"
    }

    private(set) var phase = Phase.idle
    private(set) var display: CGDirectDisplayID?
    private(set) var detail = ""
    var consent = false {
        didSet { if !consent && oldValue && active { stop() } }
    }
    var settings = Settings.load() {
        didSet {
            if settings != oldValue {
                if active { stop() }
                consent = false
                notice = ""
            }
        }
    }
    var notice = ""

    private let source: DisplaySource
    private let panel = GentlePanel()
    private var loop: ReviewLoop?
    private var revision = UUID()
    private var testDeadline: Task<Void, Never>?

    init(source: DisplaySource = DisplayCapture()) {
        self.source = source
    }

    var active: Bool { phase == .watching || phase == .starting || phase == .testing }
    var canStart: Bool { phase == .ready && consent && settings.isValid }
    var displayName: String {
        guard let display else { return "No display selected" }
        let name = NSScreen.screens.first { $0.displayID == display }?.localizedName ?? "Display"
        return "\(name) · \(display)"
    }

    func pick() async {
        guard !active, phase != .picking else { return }
        stop()
        let token = revision
        phase = .picking
        do {
            let selected = try await source.pick()
            guard token == revision else { return }
            display = selected
            phase = .ready
        } catch {
            guard token == revision else { return }
            stop()
            if !(error is CancellationError) {
                notice = (error as? CaptureFailure)?.errorDescription
                    ?? "Couldn’t select a display. Check Screen Recording access and try again."
            }
        }
    }

    func testCapture() async {
        guard phase == .ready, let display else { return }
        let token = revision
        consent = false
        phase = .testing
        notice = ""
        detail = "Starting local capture…"
        panel.close()
        var sample = CaptureTrial()
        do {
            try await source.start(on: display, onFrame: { [weak self] _ in
                guard let self, token == self.revision else { return }
                sample.record()
                self.detail = "\(sample.count) frames · no upload or recording"
            }, onLoss: { [weak self] in
                guard let self, token == self.revision else { return }
                self.stop(paused: true)
                self.notice = "Capture interrupted. " + sample.summary()
            })
            guard token == revision else { return }
            testDeadline = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                guard let self, token == self.revision else { return }
                self.stop()
                self.notice = sample.summary()
            }
        } catch {
            guard token == revision else { return }
            stop()
            notice = (error as? CaptureFailure)?.errorDescription ?? "Local test couldn’t start."
        }
    }

    func start(apiKey: String) async {
        guard canStart, let display, !apiKey.isEmpty else { return }
        let token = revision
        let client = VisionClient(apiKey: apiKey)
        let shadow = settings.observeOnly
        let review = ReviewLoop(commitment: settings.commitment, infer: { [weak self] input in
            do {
                return try await client.review(input)
            } catch VisionError.httpStatus(let code) where (300..<500).contains(code) {
                // A rejected key or quota must not trigger repeated uploads every tick.
                await self?.providerRejected(code, token: token)
                throw CancellationError()
            }
        }, deliver: { [weak self] proposal in
            guard let self, token == self.revision, self.phase == .watching else { return false }
            if shadow {
                self.detail = "Observation only · \(proposal.action.rawValue)"
                return false
            }
            return self.panel.show(proposal, on: display) { [weak self] reply in
                guard let self, token == self.revision else { return }
                self.loop?.respond(reply)
            }
        }, onStatus: { [weak self] status in
            guard let self, token == self.revision else { return }
            self.detail = status
        })
        phase = .starting
        notice = ""
        panel.close()
        loop = review
        do {
            try await source.start(on: display, onFrame: { [weak self] frame in
                guard let self, token == self.revision else { return }
                self.loop?.receive(frame)
            }, onLoss: { [weak self] in
                guard let self, token == self.revision else { return }
                self.stop(paused: true)
                self.notice = "Capture ended. Choose a display to start a new session."
            })
            guard token == revision else { return }
            phase = .watching
            detail = "Waiting for the first review…"
            review.start()
        } catch {
            guard token == revision else { return }
            stop()
            notice = (error as? CaptureFailure)?.errorDescription
                ?? "Capture couldn’t start. Check the display and Screen Recording access."
        }
    }

    private func providerRejected(_ status: Int, token: UUID) {
        guard revision == token else { return }
        stop(paused: true)
        notice = VisionError.httpStatus(status).localizedDescription
    }

    func stop(paused: Bool = false) {
        revision = UUID()
        testDeadline?.cancel()
        testDeadline = nil
        phase = paused ? .paused : .idle
        loop?.stop()
        loop = nil
        panel.close()
        source.stop()
        display = nil
        consent = false
        detail = ""
        notice = ""
    }

    func preview() {
        guard !active, let id = NSScreen.main?.displayID else { return }
        let preview = Proposal(assessment: .uncertain, action: .ask,
                               message: "Does this fit your commitment? This is a preview. Your reply stays on this Mac.")
        _ = panel.show(preview, on: id) { _ in }
    }
}
