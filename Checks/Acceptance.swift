import AppKit
import CoreVideo

@main
struct Acceptance {
    @MainActor
    static func main() async throws {
        try checkFrameEncoding()
        print("PASS  Screen pixel buffer → downscaled JPEG → multi-frame request")
        try await checkVision()
        print("PASS  Stateless vision request and Gentle validation")
        try await checkLoop()
        print("PASS  Review loop and short-term memory")
        try await checkSupervision()
        print("PASS  Setup, consent and capture lifecycle")
        if CommandLine.arguments.contains("--panel") {
            await checkPanel()
            print("PASS  Native panel delivery, focus and release")
        }
    }
}

private func checkFrameEncoding() throws {
    let output = DisplayFrameOutput(onFrame: { _ in }, onLoss: {})
    var pixels: CVPixelBuffer?
    let result = CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_32BGRA, nil, &pixels)
    precondition(result == kCVReturnSuccess)
    let buffer = pixels!
    let frames = try [0, 255].map { value -> Frame in
        CVPixelBufferLockBaseAddress(buffer, [])
        memset(CVPixelBufferGetBaseAddress(buffer)!, Int32(value), CVPixelBufferGetDataSize(buffer))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        return try output.encode(buffer, timestamp: Date(timeIntervalSince1970: Double(value)))
    }
    precondition(frames[0].thumbnail.count == 256 && frames[0].thumbnail != frames[1].thumbnail)
    let image = NSBitmapImageRep(data: frames[1].jpeg)!
    precondition(image.pixelsWide == 1600 && image.pixelsHigh == 900)
    let portrait = try output.encode(buffer, timestamp: Date(), orientation: .right)
    let rotated = NSBitmapImageRep(data: portrait.jpeg)!
    precondition(rotated.pixelsWide == 900 && rotated.pixelsHigh == 1600)
    let review = Review(commitment: Commitment(goal: "Study", exceptions: ""), frames: frames, events: [])
    let request = try VisionClient(apiKey: "synthetic").makeRequest(review)
    precondition(request.httpBody != nil)
}

@MainActor
private func checkPanel() async {
    let app = NSApplication.shared
    let panel = GentlePanel()
    let display = CGMainDisplayID()
    let note = Proposal(assessment: .offGoal, action: .remind, message: "Test reminder")
    var replies = 0
    let previousKey = app.keyWindow
    precondition(!panel.show(note, on: kCGNullDirectDisplay) { _ in replies += 1 })
    precondition(panel.show(note, on: display) { _ in replies += 1 })
    let window = app.windows.first { $0 is NSPanel && $0.isVisible }!
    precondition(app.keyWindow === previousKey && !window.isKeyWindow)
    precondition(!panel.show(note, on: display) { _ in replies += 1 })
    panel.close()
    precondition(!window.isVisible && replies == 0)
    var loop: ReviewLoop!
    loop = ReviewLoop(
        commitment: Commitment(goal: "Study", exceptions: ""),
        infer: { _ in note },
        deliver: { proposal in
            panel.show(proposal, on: display) { [weak loop] text in
                loop?.respond(text)
                replies += 1
            }
        },
        onStatus: { _ in }
    )
    loop.start()
    loop.receive(Frame(timestamp: Date(), jpeg: Data([1]), thumbnail: Array(repeating: 0, count: 256)))
    await loop.tick()?.value
    precondition(loop.eventHistory.map(\.kind) == [.delivered])
    app.windows.first { $0 is NSPanel && $0.isVisible }!.cancelOperation(nil)
    precondition(replies == 1 && loop.eventHistory.map(\.kind) == [.delivered, .dismissed])
    loop.stop()
    loop = nil
}

@MainActor
private final class TestDisplay: DisplaySource {
    var starts = 0
    var onLoss: (@MainActor () -> Void)?
    var failStart = false
    var onStarting: (() -> Void)?

    func pick() async throws -> CGDirectDisplayID { 42 }
    func start(on displayID: CGDirectDisplayID,
               onFrame: @escaping @MainActor (Frame) -> Void,
               onLoss: @escaping @MainActor () -> Void) async throws {
        precondition(displayID == 42)
        starts += 1
        self.onLoss = onLoss
        onStarting?()
        if failStart { throw CancellationError() }
    }
    func stop() { onLoss = nil }
}

@MainActor
private func checkSupervision() async throws {
    let name = "org.opennag.checks.\(UUID())"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    var settings = Settings()
    settings.commitment = Commitment(goal: "  ", exceptions: "")
    precondition(!settings.isValid)
    settings.commitment = Commitment(goal: "Study", exceptions: "Tutorials")
    try settings.save(to: defaults)
    precondition(Settings.load(from: defaults) == settings)
    let source = TestDisplay()
    let session = Supervision(source: source)
    session.settings = settings
    await session.pick()
    await session.start(apiKey: "test")
    precondition(session.phase == .ready && source.starts == 0)
    session.consent = true
    await session.start(apiKey: "")
    precondition(source.starts == 0)
    session.settings.observeOnly = true
    precondition(!session.consent)
    session.consent = true
    await session.start(apiKey: "test")
    precondition(session.phase == .watching && source.starts == 1)
    let oldLoss = source.onLoss!
    session.consent = false
    precondition(session.phase == .idle && session.display == nil && source.onLoss == nil)
    await session.pick()
    session.consent = true
    await session.start(apiKey: "test")
    oldLoss()
    precondition(session.phase == .watching)
    source.onLoss?()
    precondition(session.phase == .paused && session.display == nil && !session.consent)
    await session.pick()
    session.consent = true
    source.failStart = true
    await session.start(apiKey: "test")
    precondition(!session.active && !session.consent && !session.notice.isEmpty)
    source.failStart = false
    source.onStarting = { [weak session] in session?.stop() }
    await session.pick()
    session.consent = true
    await session.start(apiKey: "test")
    precondition(session.phase == .idle && !session.consent && source.onLoss == nil)
    source.onStarting = nil
    await session.pick()
    await session.testCapture()
    precondition(session.phase == .testing && !session.consent && !session.canStart)
    let testStarts = source.starts
    await session.start(apiKey: "test")
    precondition(source.starts == testStarts)
    source.onLoss?()
    precondition(!session.active && session.notice.contains("Capture interrupted"))
}
