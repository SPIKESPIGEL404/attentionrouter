import Foundation

private actor LoopProbe {
    private var reviews: [Review] = []
    private var waiter: CheckedContinuation<Review, Never>?
    private var inference: CheckedContinuation<Proposal, any Error>?
    private(set) var calls = 0

    func infer(_ review: Review) async throws -> Proposal {
        precondition(inference == nil)
        calls += 1
        return try await withCheckedThrowingContinuation { continuation in
            inference = continuation
            if let waiter {
                self.waiter = nil
                waiter.resume(returning: review)
            } else {
                reviews.append(review)
            }
        }
    }

    func nextReview() async -> Review {
        if !reviews.isEmpty { return reviews.removeFirst() }
        return await withCheckedContinuation { waiter = $0 }
    }

    func finish(_ result: Result<Proposal, any Error>) {
        precondition(inference != nil)
        let continuation = inference
        inference = nil
        continuation?.resume(with: result)
    }
}

private enum LoopCheckFailure: LocalizedError {
    case safe
    var errorDescription: String? { "Model temporarily unavailable" }
}

@MainActor
private final class LoopDeliveryState {
    var accepts = true
}

@MainActor
func checkLoop() async throws {
    let commitment = Commitment(goal: "Finish the draft", exceptions: "Customer research")
    let probe = LoopProbe()
    let base = Date(timeIntervalSince1970: 10_000)
    var date = base
    var displayed: [Proposal] = []
    let deliveryState = LoopDeliveryState()
    var statuses: [String] = []
    let loop = ReviewLoop(
        commitment: commitment,
        infer: { try await probe.infer($0) },
        deliver: {
            if deliveryState.accepts { displayed.append($0) }
            return deliveryState.accepts
        },
        onStatus: { statuses.append($0) }
    )
    loop.now = { date }

    func frame(_ second: TimeInterval, luma: UInt8 = 0, jpeg: Data = Data([1])) -> Frame {
        Frame(timestamp: base.addingTimeInterval(second), jpeg: jpeg, thumbnail: Array(repeating: luma, count: 256))
    }
    func receive(_ second: TimeInterval, luma: UInt8 = 0) {
        date = base.addingTimeInterval(second)
        loop.receive(frame(second, luma: luma))
    }
    func reminder(_ text: String) -> Proposal {
        Proposal(assessment: .offGoal, action: .remind, message: text)
    }
    let first = reminder("Ready to return to the draft?")

    loop.receive(frame(0))
    precondition(loop.frameHistory.isEmpty && loop.tick() == nil)
    loop.start()
    loop.start()
    receive(0)
    let startup = loop.tick()!
    let initialReview = await probe.nextReview()
    precondition(initialReview.frames.count == 1 && initialReview.events.isEmpty)
    await probe.finish(.success(Proposal(assessment: .onGoal, action: .staySilent, message: nil)))
    await startup.value
    precondition(displayed.isEmpty)

    for second in 1...70 { receive(TimeInterval(second)) }
    let changing = loop.tick()!
    let history = await probe.nextReview()
    precondition(history.commitment == commitment)
    precondition(history.frames.map(\.timestamp) == [10, 40, 60, 70].map { base.addingTimeInterval($0) })
    precondition(loop.tick() == nil)
    let callCount = await probe.calls
    precondition(callCount == 2)
    // Returning to the original image must not undo an in-flight scene invalidation.
    receive(71, luma: 255)
    receive(72)
    await probe.finish(.success(first))
    await changing.value
    precondition(displayed.isEmpty)

    receive(80)
    let delivery = loop.tick()!
    _ = await probe.nextReview()
    await probe.finish(.success(first))
    await delivery.value
    precondition(displayed == [first])
    precondition(loop.eventHistory.map(\.kind) == [.delivered])

    receive(90)
    let cooling = loop.tick()!
    let deliveredReview = await probe.nextReview()
    precondition(deliveredReview.events.map(\.kind) == [.delivered])
    await probe.finish(.success(reminder("A different reminder")))
    await cooling.value
    precondition(displayed.count == 1)
    date = base.addingTimeInterval(91)
    loop.respond("  This is customer research.  ")
    loop.respond(nil)
    precondition(loop.eventHistory.map(\.kind) == [.delivered, .reply])
    precondition(loop.eventHistory.last?.text == "This is customer research.")

    receive(100)
    let replyCooldown = loop.tick()!
    _ = await probe.nextReview()
    await probe.finish(.success(reminder("Not immediately after a reply")))
    await replyCooldown.value
    precondition(displayed.count == 1)

    receive(160)
    let duplicate = loop.tick()!
    let correctedReview = await probe.nextReview()
    precondition(correctedReview.events.last?.text == "This is customer research.")
    await probe.finish(.success(reminder(" READY  TO RETURN TO THE DRAFT? ")))
    await duplicate.value
    precondition(displayed.count == 1)

    deliveryState.accepts = false
    receive(170)
    let rejected = loop.tick()!
    _ = await probe.nextReview()
    let second = reminder("Your draft is waiting.")
    await probe.finish(.success(second))
    await rejected.value
    precondition(loop.eventHistory.count == 2)
    deliveryState.accepts = true
    receive(180)
    let retry = loop.tick()!
    _ = await probe.nextReview()
    await probe.finish(.success(second))
    await retry.value
    precondition(displayed == [first, second])

    receive(250)
    let responding = loop.tick()!
    _ = await probe.nextReview()
    date = base.addingTimeInterval(251)
    loop.respond(nil)
    await probe.finish(.success(reminder("Must not replace a dismissed panel")))
    await responding.value
    precondition(displayed.count == 2)
    precondition(loop.eventHistory.last?.kind == .dismissed)

    receive(320)
    let staleCapture = loop.tick()!
    _ = await probe.nextReview()
    date = base.addingTimeInterval(326)
    await probe.finish(.success(reminder("The capture has stopped updating")))
    await staleCapture.value
    precondition(displayed.count == 2 && statuses.last == "Screen changed; waiting for next review")

    receive(400)
    let expired = loop.tick()!
    _ = await probe.nextReview()
    receive(421)
    precondition(loop.tick() == nil)
    await probe.finish(.success(reminder("Too late")))
    await expired.value
    precondition(displayed.count == 2 && statuses.last == "Review timed out")
    date = base.addingTimeInterval(430)
    precondition(loop.tick() == nil)

    receive(440)
    let failed = loop.tick()!
    _ = await probe.nextReview()
    await probe.finish(.failure(LoopCheckFailure.safe))
    await failed.value
    precondition(statuses.last == "Model temporarily unavailable" && displayed.count == 2)
    receive(450)
    let unsafeFailure = loop.tick()!
    _ = await probe.nextReview()
    await probe.finish(.failure(NSError(domain: "private screen content", code: 1)))
    await unsafeFailure.value
    precondition(statuses.last == "Review unavailable")

    receive(455)
    let returning = loop.tick()!
    _ = await probe.nextReview()
    loop.discardVisualContext()
    await probe.finish(.success(reminder("Do not show over OpenNag")))
    await returning.value
    precondition(loop.frameHistory.isEmpty && loop.tick() == nil && displayed.count == 2)

    receive(460)
    let stopped = loop.tick()!
    let afterReturn = await probe.nextReview()
    precondition(afterReturn.frames.count == 1 && afterReturn.events.last?.kind == .dismissed)
    loop.stop()
    loop.respond("Ignored")
    loop.start()
    receive(461)
    await probe.finish(.success(reminder("Must never arrive after stop")))
    await stopped.value
    precondition(displayed.count == 2 && statuses.last == "Stopped")
    precondition(loop.tick() == nil && loop.frameHistory.isEmpty && loop.eventHistory.isEmpty)

    let memoryProbe = LoopProbe()
    let memory = ReviewLoop(
        commitment: commitment,
        infer: { try await memoryProbe.infer($0) },
        deliver: { _ in true },
        onStatus: { _ in }
    )
    date = base
    memory.now = { date }
    memory.start()
    for index in 0..<5_000 {
        let second = TimeInterval(index) / 30
        date = base.addingTimeInterval(second)
        memory.receive(frame(second))
    }
    precondition(memory.frameHistory.count <= 72)
    precondition(memory.frameHistory.first!.timestamp >= date.addingTimeInterval(-70))
    let largeJPEG = Data(repeating: 1, count: 4 * 1_024 * 1_024)
    for second in 200..<220 {
        date = base.addingTimeInterval(TimeInterval(second))
        memory.receive(frame(TimeInterval(second), jpeg: largeJPEG))
    }
    precondition(memory.frameHistory.reduce(0) { $0 + $1.jpeg.count } <= 32 * 1_024 * 1_024)
    let retained = memory.frameHistory.count
    date = base.addingTimeInterval(220)
    memory.receive(Frame(timestamp: date, jpeg: Data([1]), thumbnail: []))
    memory.receive(frame(220, jpeg: Data(repeating: 1, count: 4 * 1_024 * 1_024 + 1)))
    memory.receive(frame(218))
    memory.receive(frame(221))
    precondition(memory.frameHistory.count == retained)

    for index in 0..<20 {
        let second = 300 + TimeInterval(index * 61)
        date = base.addingTimeInterval(second)
        memory.receive(frame(second))
        let work = memory.tick()!
        let review = await memoryProbe.nextReview()
        precondition(review.events.count <= 12)
        if index == 0 { precondition(review.events.isEmpty) }
        await memoryProbe.finish(.success(reminder("Reminder \(index)")))
        await work.value
        memory.respond(index.isMultiple(of: 2) ? String(repeating: "é", count: 3_000) : nil)
        precondition(memory.eventHistory.count <= 12)
        precondition(memory.eventHistory.allSatisfy { $0.text.utf8.count <= 2_050 })
    }
    precondition(memory.eventHistory.count == 12)
    date = base.addingTimeInterval(2_000)
    memory.receive(frame(2_000))
    let notStarted = memory.tick()!
    date = base.addingTimeInterval(2_020)
    memory.receive(frame(2_020))
    precondition(memory.tick() == nil)
    await notStarted.value
    // Cancellation before the inference task even starts must release the slot.
    let recovered = memory.tick()!
    _ = await memoryProbe.nextReview()
    await memoryProbe.finish(.success(Proposal(assessment: .onGoal, action: .staySilent, message: nil)))
    await recovered.value
    memory.stop()
    precondition(memory.frameHistory.isEmpty && memory.eventHistory.isEmpty)
}
