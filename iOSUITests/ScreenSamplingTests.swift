import XCTest

// ScreenCaptureKit is absent from the iOS simulator SDK. The XCTest runner, not
// the installed app, supplies display frames for this integration test.
final class ScreenSamplingTests: XCTestCase {
    private actor Samples {
        var sizes: [Int] = []
        func review(_ input: Review) -> Proposal {
            sizes.append(input.frames.count)
            return Proposal(assessment: .onGoal, action: .staySilent, message: nil)
        }
    }

    @MainActor
    func testOneMinuteOfDisplayFrames() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["Play sample"].waitForExistence(timeout: 8))
        let samples = Samples()
        let loop = ReviewLoop(commitment: Commitment(goal: "Study Swift", exceptions: ""),
                              infer: { await samples.review($0) },
                              deliver: { _ in XCTFail("Local capture must stay silent"); return false },
                              onStatus: { _ in })
        loop.start()
        defer { loop.stop() }
        let clock = ContinuousClock()
        let start = clock.now
        var count = 0
        var maxGap: TimeInterval = 0
        var previous = Date()
        for second in 0...60 {
            try await clock.sleep(until: start.advanced(by: .seconds(second)))
            if second == 6 { app.buttons["Play sample"].tap() }
            if second == 16 { app.buttons["Dismiss"].tap() }
            if second == 28 { app.buttons["Stop"].tap() }
            let frame = try autoreleasepool {
                let image = XCUIScreen.main.screenshot().image
                let timestamp = Date()
                let jpeg = try XCTUnwrap(image.jpegData(compressionQuality: 0.7))
                let cgImage = try XCTUnwrap(image.cgImage)
                var thumbnail = [UInt8](repeating: 0, count: 256)
                try thumbnail.withUnsafeMutableBytes {
                    let context = try XCTUnwrap(CGContext(data: $0.baseAddress, width: 16, height: 16,
                                                          bitsPerComponent: 8, bytesPerRow: 16,
                                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
                    context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 16, height: 16))
                }
                return Frame(timestamp: timestamp, jpeg: jpeg, thumbnail: thumbnail)
            }
            maxGap = max(maxGap, frame.timestamp.timeIntervalSince(previous))
            previous = frame.timestamp
            loop.receive(frame)
            count += 1
        }
        // The 60s screenshot and the sixth tick both need the main actor. Leave
        // the last tick a scheduling window before reading the inference actor.
        try await clock.sleep(until: start.advanced(by: .seconds(61)))
        let sizes = await samples.sizes
        let report = XCTAttachment(string: "OpenNag sample: \(count) captures; longest interval \(maxGap) s; review frame counts \(sizes)")
        report.name = "Display sampling results"
        report.lifetime = .keepAlways
        add(report)
        XCTAssertLessThan(maxGap, 5)
        XCTAssertEqual(sizes.count, 6)
        XCTAssertEqual(sizes.last, 4)
        XCTAssertGreaterThan(Set(loop.frameHistory.map(\.thumbnail)).count, 1)
        loop.stop()
        XCTAssertTrue(loop.frameHistory.isEmpty)
    }
}
