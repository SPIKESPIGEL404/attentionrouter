import SwiftUI

@MainActor @Observable
final class Session {
    enum Source { case sample, photos, live }
    static let example = Commitment(goal: "Keep me focused on my Swift lesson. Remind me if I drift into entertainment.",
                                    exceptions: "Programming tutorials and documentation")
    var settings = Settings.load()
    var images: [Data] = []
    var source = Source.sample
    var usePhotos: Bool { source == .photos }
    var isLive: Bool { source == .live }
    #if canImport(ScreenCaptureKit)
    var live: LiveMonitor?
    #if DEBUG
    let pilot = DevicePilot()

    func startDevicePilot() {
        guard let pilot, pilot.ready, consent, isLive, !active else { return }
        beginLive(client: nil)
    }
    #endif
    var liveReply: String {
        get { live?.reply ?? "" }
        set { live?.reply = newValue }
    }
    #endif
    var consent = false
    var status = ""
    var proposal: Proposal?
    var reviewing = false
    var active = false
    var reply = ""
    private var loop: ReviewLoop?
    private var revision = UUID()
    private var timeout: Task<Void, Never>?

    var testingGPT: Bool {
        #if DEBUG && canImport(ScreenCaptureKit)
        pilot != nil
        #else
        false
        #endif
    }

    var commitment: Commitment {
        #if DEBUG && canImport(ScreenCaptureKit)
        if testingGPT { return DevicePilot.goal }
        #endif
        return source == .sample ? Self.example : settings.commitment
    }
    var canReview: Bool { !reviewing && (source == .sample || (settings.isValid && consent && (isLive || images.count >= 2))) }

    func clear(_ message: String = "") {
        revision = UUID()
        status = message
        #if canImport(ScreenCaptureKit)
        if let live { status += live.testSummary }
        live?.stop()
        live = nil
        #endif
        timeout?.cancel()
        loop?.stop()
        loop = nil
        active = false
        reviewing = false
        consent = false
        proposal = nil
        reply = ""
        images = []
    }

    private func client(key: String) throws -> VisionClient {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            guard trimmed.utf8.count <= 512, trimmed.utf8.allSatisfy({ (33...126).contains($0) }) else {
                throw VisionError.invalidAPIKey
            }
            try APIKey.save(trimmed)
        }
        guard let saved = try APIKey.read(), !saved.isEmpty else { throw VisionError.invalidAPIKey }
        try settings.save()
        return VisionClient(apiKey: saved)
    }

    #if canImport(ScreenCaptureKit)
    func startLiveTest() {
        guard isLive, !active, !testingGPT else { return }
        consent = false
        beginLive(client: nil)
    }

    private func beginLive(client: VisionClient?) {
        let token = revision
        let monitor = LiveMonitor { [weak self] message in
            guard let self, token == self.revision else { return }
            self.clear(message)
        }
        live = monitor
        #if DEBUG
        monitor.pilot = pilot
        #endif
        active = true
        status = ""
        monitor.start(commitment: commitment, client: client, observeOnly: !testingGPT && settings.observeOnly)
    }
    #endif

    func start(key: String) {
        guard canReview, !active, !testingGPT else { return }
        let infer: @Sendable (Review) async throws -> Proposal
        do {
            if isLive {
                #if canImport(ScreenCaptureKit)
                beginLive(client: try client(key: key))
                #endif
                return
            } else if usePhotos {
                let client = try client(key: key)
                infer = { try await client.review($0) }
            } else {
                images = try SamplePage.images()
                #if DEBUG && targetEnvironment(simulator)
                if let address = ProcessInfo.processInfo.environment["OPENNAG_SAMPLE_ENDPOINT"] {
                    infer = { try await SamplePilot.send($0, to: address) }
                } else {
                    infer = Self.preview
                }
                #else
                infer = Self.preview
                #endif
            }
        } catch {
            status = (error as? VisionError)?.localizedDescription ?? "Couldn’t access Keychain or save settings."
            return
        }
        active = true
        let token = revision
        let review = ReviewLoop(commitment: commitment, infer: infer, deliver: { [weak self] value in
            guard let self, self.revision == token else { return false }
            self.proposal = value
            return true
        }, onStatus: { [weak self] message in
            guard let self, self.revision == token else { return }
            self.status = message == "Watching" ? "On track · no reminder" : message
        })
        loop = review
        // A replay evaluates the same point in the timeline, including after a correction.
        let snapshot = Date()
        review.now = { snapshot }
        review.start(schedule: false)
        for (jpeg, offset) in zip(images, Timeline.offsets.suffix(images.count)) {
            review.receive(Frame(timestamp: snapshot.addingTimeInterval(offset), jpeg: jpeg,
                                 thumbnail: Array(repeating: 0, count: 256)))
        }
        evaluate()
    }

    private nonisolated static func preview(_ review: Review) async throws -> Proposal {
        if review.events.contains(where: { $0.kind == .reply }) {
            return Proposal(assessment: .uncertain, action: .staySilent, message: nil)
        }
        return Proposal(assessment: .offGoal, action: .remind,
                        message: "Your Swift lesson turned into a few unrelated videos. Ready to get back to coding?")
    }

    private func evaluate() {
        guard let loop, !reviewing else { return }
        let token = revision
        reviewing = true
        let work = loop.tick()
        Task { [weak self] in
            await work?.value
            guard let self, token == self.revision else { return }
            reviewing = false
            if proposal != nil {
                timeout = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(20)) } catch { return }
                    guard let self, token == self.revision, self.reply.isEmpty else { return }
                    self.respond(send: false)
                }
            }
        }
    }

    func respond(send: Bool) {
        guard proposal != nil else { return }
        timeout?.cancel()
        proposal = nil
        loop?.respond(send ? reply : nil)
        reply = ""
        if send { evaluate() }
    }
}
