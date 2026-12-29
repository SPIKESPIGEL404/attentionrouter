#if canImport(ScreenCaptureKit)
import SwiftUI
import UserNotifications

@MainActor @Observable
final class LiveMonitor {
    private(set) var status = "Preparing screen sharing…"
    private(set) var frames = 0
    private(set) var backgroundFrames = 0
    private(set) var reviews = 0
    private(set) var successes = 0
    private var totalMs = 0
    private var cancellations = 0
    private var notifications = 0
    private var listed = 0
    private var replies = 0
    private var dismissals = 0
    private var meanMs: Int { successes == 0 ? 0 : totalMs / successes }
    #if DEBUG
    var pilot: DevicePilot?
    #endif
    private var limit: TimeInterval?
    private var deadline: ContinuousClock.Instant?
    private(set) var localTest = false
    private(set) var proposal: Proposal?
    var reply = ""

    private let ended: (String) -> Void
    private var capture: DeviceCapture?
    private var loop: ReviewLoop?
    private var started = false
    private var stopped = false
    private var backgroundSince: Date?
    private var lastFrame: Date?
    private var longestGap: TimeInterval = 0
    private var watchdog: Task<Void, Never>?
    private var responseTimeout: Task<Void, Never>?
    private var noticeID: String?
    private let center = UNUserNotificationCenter.current()

    init(ended: @escaping (String) -> Void) {
        self.ended = ended
    }

    func start(commitment: Commitment, client: VisionClient?, observeOnly: Bool) {
        let infer: (@Sendable (Review) async throws -> Proposal)?
        if let client {
            infer = { try await client.review($0) }
        } else {
            #if DEBUG
            if let pilot {
                limit = 90
                pilot.disconnected = { [weak self] in self?.finish("USB disconnected.") }
                infer = { try await pilot.review($0) }
            } else {
                infer = nil
            }
            #else
            infer = nil
            #endif
        }
        localTest = infer == nil
        if localTest { limit = 60 }
        Task { [weak self] in
            guard let self, !stopped else { return }
            if let infer {
                if !observeOnly {
                    let allowed = try? await center.requestAuthorization(options: [.alert])
                    guard !stopped else { return }
                    guard allowed == true else {
                        ended("Allow notifications in Settings or choose Observe only.")
                        return
                    }
                }
                loop = ReviewLoop(commitment: commitment, usesNotifications: true, infer: { [weak self] input in
                    try Task.checkCancellation()
                    guard await self?.beginReview() == true else { throw CancellationError() }
                    let start = ContinuousClock.now
                    do {
                        let proposal = try await infer(input)
                        try Task.checkCancellation()
                        let elapsed = start.duration(to: .now).components
                        await self?.completedReview(ms: Int(elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000))
                        return proposal
                    } catch VisionError.httpStatus(let code) where (300..<500).contains(code) {
                        await self?.finish(VisionError.httpStatus(code).localizedDescription)
                        throw CancellationError()
                    } catch is CancellationError {
                        await self?.cancelledReview()
                        throw CancellationError()
                    }
                }, deliver: { [weak self] value in
                    guard let self, self.canReview else { return false }
                    if observeOnly {
                        self.status = "Observe only · \(value.action.rawValue)"
                        return false
                    }
                    return await self.notify(value)
                }, onStatus: { [weak self] text in
                    if self?.backgroundSince != nil { self?.status = text }
                })
            }
            guard !stopped else { return }
            guard UIApplication.shared.applicationState != .background else {
                ended("Return to OpenNag to start sharing.")
                return
            }
            status = "Choose the entire display in the system picker."
            let source = DeviceCapture(frame: { [weak self] in self?.receive($0) },
                                       started: { [weak self] in self?.didStart() },
                                       ended: { [weak self] in self?.finish($0) })
            capture = source
            source.present()
        }
    }

    private func didStart() {
        guard !stopped else { return }
        started = true
        if let limit { deadline = .now.advanced(by: .seconds(limit)) }
        #if DEBUG
        pilot?.report(["start": 1])
        #endif
        loop?.start()
        let start = Date()
        status = localTest ? "Local test · switch apps for up to 60 seconds." : "Switch apps to begin reviewing."
        if localTest { capture?.setSampling(true) }
        setBackground(UIApplication.shared.applicationState == .background)
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self, !stopped else { return }
                if let deadline, ContinuousClock.now >= deadline {
                    finish(localTest ? "Local test complete." : "GPT test complete.")
                    return
                }
                if localTest || backgroundSince != nil {
                    let since = max(lastFrame ?? start, localTest ? start : backgroundSince ?? start)
                    if Date().timeIntervalSince(since) > 15 {
                        finish("Capture stalled. Start a new session.")
                        return
                    }
                }
            }
        }
    }

    func setBackground(_ background: Bool) {
        guard started, !stopped else { return }
        backgroundSince = background ? Date() : nil
        if localTest { return }
        // Unlike macOS, iOS can't exclude our windows from a display filter.
        capture?.setSampling(background)
        if !background {
            loop?.discardVisualContext()
            removeNotice()
        }
    }

    private var canReview: Bool {
        started && !stopped && backgroundSince != nil &&
        (deadline.map { ContinuousClock.now < $0 } ?? true) &&
        UIApplication.shared.applicationState == .background && UIApplication.shared.isProtectedDataAvailable
    }

    private func beginReview() -> Bool {
        guard canReview, limit == nil || reviews < 8 else { return false }
        reviews += 1
        return true
    }

    private func completedReview(ms: Int) {
        guard !stopped else { return }
        successes += 1
        totalMs += ms
        report()
    }

    private func cancelledReview() {
        guard !stopped else { return }
        cancellations += 1
        report()
    }

    private func report(final: Bool = false) {
        #if DEBUG
        pilot?.report(["frames": frames, "background": backgroundFrames, "gapMs": Int(longestGap * 1000),
                       "reviews": reviews, "success": successes, "cancelled": cancellations, "meanMs": meanMs,
                       "notifications": notifications, "listed": listed, "replies": replies,
                       "dismissals": dismissals, "end": final ? 1 : 0], final: final)
        #endif
    }

    private func receive(_ frame: Frame) {
        guard started, !stopped, (0...3).contains(Date().timeIntervalSince(frame.timestamp)) else { return }
        let outside = canReview && frame.timestamp >= (backgroundSince ?? .distantFuture)
        guard localTest || outside else { return }
        if let lastFrame, localTest || lastFrame >= (backgroundSince ?? .distantFuture) {
            longestGap = max(longestGap, frame.timestamp.timeIntervalSince(lastFrame))
        }
        lastFrame = frame.timestamp
        frames += 1
        if outside { backgroundFrames += 1 }
        loop?.receive(frame)
    }

    private func notify(_ value: Proposal) async -> Bool {
        let id = UUID().uuidString
        let content = UNMutableNotificationContent()
        content.title = value.action == .ask ? "A quick check-in" : "A gentle reminder"
        // Keep private screen details out of Notification Center.
        content.body = "Open OpenNag to review your commitment or reply."
        noticeID = id
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        } catch {
            guard !Task.isCancelled else { return false }
            finish("Couldn’t deliver a notification. Check notification settings.")
            return false
        }
        guard !stopped, !Task.isCancelled, noticeID == id else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            center.removeDeliveredNotifications(withIdentifiers: [id])
            return false
        }
        proposal = value
        notifications += 1
        report()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, noticeID == id,
                  await center.deliveredNotifications().contains(where: { $0.request.identifier == id }),
                  !stopped else { return }
            listed += 1
            report()
        }
        responseTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            guard let self, reply.isEmpty else { return }
            respond(send: false)
        }
        return true
    }

    func respond(send: Bool) {
        guard proposal != nil else { return }
        responseTimeout?.cancel()
        removeNotice()
        proposal = nil
        loop?.respond(send ? reply : nil)
        if send { replies += 1 } else { dismissals += 1 }
        report()
        status = send ? "Reply noted" : "Dismissed"
        reply = ""
    }

    private func removeNotice() {
        guard let noticeID else { return }
        center.removePendingNotificationRequests(withIdentifiers: [noticeID])
        center.removeDeliveredNotifications(withIdentifiers: [noticeID])
        self.noticeID = nil
    }

    private func finish(_ message: String) {
        guard !stopped else { return }
        ended(message)
    }

    var reviewSummary: String {
        "\(successes)/\(reviews) successful · \(meanMs) ms avg · \(notifications) alerts requested · \(listed) listed · \(replies) replies"
    }

    var testSummary: String {
        guard started else { return "" }
        return String(format: " %d frames · %d in background · longest gap %.1f s.", frames, backgroundFrames, longestGap)
            + (localTest ? "" : "\n" + reviewSummary)
    }

    func stop() {
        stopped = true
        report(final: true)
        watchdog?.cancel()
        responseTimeout?.cancel()
        capture?.stop()
        capture = nil
        loop?.stop()
        loop = nil
        removeNotice()
        proposal = nil
        reply = ""
    }
}
#endif
