import Foundation

@MainActor
final class ReviewLoop {
    private let commitment: Commitment
    private let infer: @Sendable (Review) async throws -> Proposal
    private let deliver: @MainActor (Proposal) async -> Bool
    private let usesNotifications: Bool
    private let onStatus: @MainActor (String) -> Void

    // The checks drive the real tick with a synthetic clock instead of sleeping.
    var now: @MainActor () -> Date = Date.init
    private(set) var frameHistory: [Frame] = []
    private(set) var eventHistory: [SessionEvent] = []

    private var latestFrame: Frame?
    private var historyBytes = 0
    private var running = false
    private var stopped = false
    private var timerTask: Task<Void, Never>?
    private var inferenceTask: Task<Void, Never>?
    private var pending: Pending?
    private var awaitingResponse = false
    private var cooldownUntil = Date.distantPast
    private var deliveredMessages: [(key: String, at: Date)] = []

    private struct Pending {
        let startedAt: Date
        let observedAt: Date
        let thumbnail: [UInt8]
        var stale = false
        var timedOut = false
    }

    init(
        commitment: Commitment,
        usesNotifications: Bool = false,
        infer: @escaping @Sendable (Review) async throws -> Proposal,
        deliver: @escaping @MainActor (Proposal) async -> Bool,
        onStatus: @escaping @MainActor (String) -> Void
    ) {
        self.commitment = commitment
        self.usesNotifications = usesNotifications
        self.infer = infer
        self.deliver = deliver
        self.onStatus = onStatus
    }

    deinit {
        timerTask?.cancel()
        inferenceTask?.cancel()
    }

    func start(schedule: Bool = true) {
        guard !running, !stopped else { return }
        running = true
        guard schedule else { return }
        let clock = ContinuousClock()
        let firstDeadline = clock.now.advanced(by: .seconds(10))
        timerTask = Task { [weak self] in
            var deadline = firstDeadline
            while !Task.isCancelled {
                do {
                    try await clock.sleep(until: deadline)
                } catch {
                    return
                }
                guard !Task.isCancelled, let self else { return }
                self.tick()
                deadline = deadline.advanced(by: .seconds(10))
                if deadline <= clock.now {
                    // Skip missed deadlines, rather than queueing reviews after sleep/load.
                    let missed = deadline.duration(to: clock.now).components.seconds / 10 + 1
                    deadline = deadline.advanced(by: .seconds(missed * 10))
                }
            }
        }
        onStatus("Waiting for screen")
    }

    func receive(_ frame: Frame) {
        guard running, !frame.jpeg.isEmpty, frame.jpeg.count <= 4 * 1_024 * 1_024,
              frame.thumbnail.count == 256,
              frame.timestamp.timeIntervalSinceReferenceDate.isFinite else { return }
        let date = now()
        guard (0...70).contains(date.timeIntervalSince(frame.timestamp)),
              latestFrame.map({ frame.timestamp > $0.timestamp }) ?? true else { return }

        if let pending, Self.sceneChanged(pending.thumbnail, frame.thumbnail) {
            self.pending?.stale = true
        }
        latestFrame = frame
        // Retain at most one full image per second, but inspect every incoming scene.
        if frameHistory.last.map({ frame.timestamp.timeIntervalSince($0.timestamp) >= 1 }) ?? true {
            frameHistory.append(frame)
            historyBytes += frame.jpeg.count
        }
        pruneFrames(at: date)
    }

    func respond(_ reply: String?) {
        guard running, awaitingResponse else { return }
        awaitingResponse = false
        pending?.stale = true
        let text = reply?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        record(SessionEvent(kind: text.isEmpty ? .dismissed : .reply, text: Self.bounded(text)))
        cooldownUntil = now().addingTimeInterval(60)
        onStatus(text.isEmpty ? "Dismissed" : "Reply noted")
    }

    func discardVisualContext() {
        pending?.stale = true
        inferenceTask?.cancel()
        latestFrame = nil
        frameHistory.removeAll(keepingCapacity: false)
        historyBytes = 0
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        running = false
        timerTask?.cancel()
        timerTask = nil
        discardVisualContext()
        inferenceTask = nil
        pending = nil
        eventHistory.removeAll(keepingCapacity: false)
        deliveredMessages.removeAll(keepingCapacity: false)
        awaitingResponse = false
        cooldownUntil = .distantPast
        onStatus("Stopped")
    }

    @discardableResult
    func tick() -> Task<Void, Never>? {
        guard running else { return nil }
        let date = now()
        pruneFrames(at: date)
        if let pending {
            if date.timeIntervalSince(pending.startedAt) >= 20 {
                self.pending?.timedOut = true
                inferenceTask?.cancel()
                onStatus("Review timed out")
            } else {
                onStatus("Review in progress")
            }
            // Even an inference implementation ignoring cancellation cannot overlap another.
            return nil
        }
        guard let latestFrame, (0...5).contains(date.timeIntervalSince(latestFrame.timestamp)) else {
            onStatus("Waiting for a fresh screen")
            return nil
        }
        var candidates = frameHistory
        if candidates.last?.timestamp != latestFrame.timestamp {
            candidates.append(latestFrame)
        }
        var selected: [Frame] = []
        for offset: TimeInterval in [60, 30, 10, 0] {
            let target = date.addingTimeInterval(-offset)
            if let frame = candidates.min(by: {
                abs($0.timestamp.timeIntervalSince(target)) < abs($1.timestamp.timeIntervalSince(target))
            }), !selected.contains(where: { $0.timestamp == frame.timestamp }) {
                selected.append(frame)
            }
        }
        selected.sort { $0.timestamp < $1.timestamp }
        let review = Review(commitment: commitment, frames: selected, events: eventHistory)
        pending = Pending(startedAt: date, observedAt: latestFrame.timestamp, thumbnail: latestFrame.thumbnail)
        let infer = infer
        let task = Task { [weak self] in
            guard !Task.isCancelled else {
                await self?.complete(.failure(CancellationError()))
                return
            }
            do {
                let proposal = try await infer(review)
                await self?.complete(.success(proposal))
            } catch {
                await self?.complete(.failure(error))
            }
        }
        inferenceTask = task
        onStatus("Reviewing")
        return task
    }

    private func complete(_ result: Result<Proposal, any Error>) async {
        guard running, let pending else { return }
        defer {
            inferenceTask = nil
            self.pending = nil
        }
        if pending.stale, Task.isCancelled { return }
        let date = now()
        if pending.timedOut || date.timeIntervalSince(pending.startedAt) >= 20 {
            onStatus("Review timed out")
            return
        }
        switch result {
        case .failure(let error):
            let safe = (error as? any LocalizedError)?.errorDescription ?? "Review unavailable"
            onStatus(String(safe.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(120)))
        case .success(let proposal):
            guard !pending.stale,
                  (0..<20).contains(date.timeIntervalSince(pending.observedAt)),
                  let latestFrame, (0...5).contains(date.timeIntervalSince(latestFrame.timestamp)) else {
                onStatus("Screen changed; waiting for next review")
                return
            }
            guard proposal.action != .staySilent else {
                onStatus("Watching")
                return
            }
            guard let message = proposal.message, message.utf8.count <= 2_048,
                  !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                onStatus("Review unavailable")
                return
            }
            let key = message.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
            deliveredMessages.removeAll { date.timeIntervalSince($0.at) >= 300 }
            guard !awaitingResponse, date >= cooldownUntil,
                  !deliveredMessages.contains(where: { $0.key == key }) else {
                onStatus("Watching; reminder suppressed")
                return
            }
            guard await deliver(proposal), running, !Task.isCancelled else { return }
            record(SessionEvent(kind: usesNotifications ? .notificationRequested : .delivered, text: message))
            awaitingResponse = true
            cooldownUntil = date.addingTimeInterval(60)
            deliveredMessages.append((key, date))
            if deliveredMessages.count > 12 {
                deliveredMessages.removeFirst(deliveredMessages.count - 12)
            }
            onStatus(usesNotifications ? "Notification requested" : (proposal.action == .ask ? "Question shown" : "Reminder shown"))
        }
    }

    private func pruneFrames(at date: Date) {
        while let first = frameHistory.first,
              date.timeIntervalSince(first.timestamp) > 70
                || frameHistory.count > 72 || historyBytes > 32 * 1_024 * 1_024 {
            historyBytes -= first.jpeg.count
            frameHistory.removeFirst()
        }
        if let latestFrame, date.timeIntervalSince(latestFrame.timestamp) > 70 {
            self.latestFrame = nil
        }
    }

    private func record(_ event: SessionEvent) {
        eventHistory.append(event)
        if eventHistory.count > 12 {
            eventHistory.removeFirst(eventHistory.count - 12)
        }
    }

    private static func bounded(_ text: String) -> String {
        let prefix = String(decoding: text.utf8.prefix(2_000), as: UTF8.self)
        return prefix.components(separatedBy: .controlCharacters).joined(separator: " ")
    }

    private static func sceneChanged(_ before: [UInt8], _ after: [UInt8]) -> Bool {
        // Conservative veto only: a changed scene never causes an intervention.
        let difference = zip(before, after).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        return difference >= 256 * 20
    }
}
