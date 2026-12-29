#if canImport(ScreenCaptureKit)
import Foundation
import CoreImage
import CoreMedia
import ImageIO
import ScreenCaptureKit
import Synchronization
import UniformTypeIdentifiers

struct CaptureFailure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

#if os(macOS)
import AppKit

@MainActor
final class DisplayCapture {
    private var generation = UUID()
    private var selectedDisplayID: CGDirectDisplayID?
    private var picking: CheckedContinuation<CGDirectDisplayID, any Error>?
    private var starting: CheckedContinuation<Void, any Error>?
    private var pickerObserver: DisplayPickerObserver?
    private var capture: DisplayStream?
    private var onLoss: (@MainActor () -> Void)?
    private var observers: [(NotificationCenter, any NSObjectProtocol)] = []
    private var watchdog: Task<Void, Never>?
    private var lastFrameAt: ContinuousClock.Instant?
    private var lastFrameTimestamp: Date?

    init() {}

    isolated deinit {
        stop()
    }

    func pick() async throws -> CGDirectDisplayID {
        try Task.checkCancellation()
        stop()
        // Rebuilding the picker filter to exclude our own windows needs the full TCC grant.
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            throw CaptureFailure("Allow OpenNag under Privacy & Security → Screen & System Audio Recording, then reopen the app.")
        }
        let token = generation
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                picking = continuation
                guard !Task.isCancelled else {
                    stop()
                    return
                }
                guard observationIsAvailable else {
                    end(with: CaptureFailure("The screen is locked, asleep, or unavailable."), notifyLoss: false)
                    return
                }
                let observer = DisplayPickerObserver { [weak self] event in
                    guard let self, self.generation == token else { return }
                    self.handlePicker(event)
                }
                pickerObserver = observer
                let picker = SCContentSharingPicker.shared
                picker.defaultConfiguration = pickerConfiguration
                picker.maximumStreamCount = 1
                picker.add(observer)
                picker.isActive = true
                monitor(token: token)
                picker.present(using: .display)
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self, self.generation == token else { return }
                self.stop()
            }
        }
    }

    func start(
        on displayID: CGDirectDisplayID,
        onFrame: @escaping @MainActor (Frame) -> Void,
        onLoss: @escaping @MainActor () -> Void
    ) async throws {
        try Task.checkCancellation()
        guard selectedDisplayID == displayID, pickerObserver != nil else {
            throw CaptureFailure("Choose this display with the system picker before starting capture.")
        }
        guard capture == nil, starting == nil else {
            throw CaptureFailure("Display capture is already starting or running.")
        }
        self.onLoss = onLoss
        let token = generation
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                starting = continuation
                guard !Task.isCancelled else {
                    stop()
                    return
                }
                guard checkAvailability() else { return }
                SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) {
                    [weak self] content, error in
                    let snapshot = content.map(ReadOnlyShareableContent.init)
                    Task { @MainActor in
                        guard let self, self.generation == token, self.starting != nil else { return }
                        guard self.checkAvailability() else { return }
                        guard let content = snapshot?.value else {
                            self.end(with: error ?? CaptureFailure("Screen content is unavailable."), notifyLoss: true)
                            return
                        }
                        self.prepareStream(content, displayID: displayID, token: token, onFrame: onFrame)
                    }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self, self.generation == token else { return }
                self.stop()
            }
        }
    }

    /// Invalidates callbacks immediately; ScreenCaptureKit teardown finishes asynchronously.
    func stop() {
        end(with: CancellationError(), notifyLoss: false)
    }

    private var pickerConfiguration: SCContentSharingPickerConfiguration {
        var configuration = SCContentSharingPickerConfiguration()
        configuration.allowedPickerModes = [.singleDisplay]
        configuration.allowsChangingSelectedContent = false
        configuration.excludedBundleIDs = Bundle.main.bundleIdentifier.map { [$0] } ?? []
        return configuration
    }

    private func handlePicker(_ event: DisplayPickerObserver.Event) {
        switch event {
        case let .selected(displayID, streamID):
            guard picking != nil, streamID == nil else {
                // Never follow an unsolicited picker update to another display or filter.
                end(with: CaptureFailure("The capture selection changed. Choose a display again."), notifyLoss: true)
                return
            }
            guard let displayID else {
                end(with: CaptureFailure("Select exactly one entire display."), notifyLoss: false)
                return
            }
            selectedDisplayID = displayID
            guard checkAvailability() else { return }
            let continuation = picking
            picking = nil
            continuation?.resume(returning: displayID)
        case .cancelled:
            if picking != nil { stop() }
        case let .failed(error):
            end(with: error, notifyLoss: true)
        }
    }

    private func prepareStream(
        _ content: SCShareableContent,
        displayID: CGDirectDisplayID,
        token: UUID,
        onFrame: @escaping @MainActor (Frame) -> Void
    ) {
        guard let display = content.displays.first(where: { $0.displayID == displayID }),
              display.width > 0, display.height > 0 else {
            end(with: CaptureFailure("The selected display is no longer available."), notifyLoss: true)
            return
        }
        let ownApps = content.applications.filter {
            $0.processID == ProcessInfo.processInfo.processIdentifier
                || (Bundle.main.bundleIdentifier != nil && $0.bundleIdentifier == Bundle.main.bundleIdentifier)
        }
        guard ownApps.contains(where: { $0.processID == ProcessInfo.processInfo.processIdentifier }) else {
            end(with: CaptureFailure("Unable to exclude this application's windows from capture."), notifyLoss: true)
            return
        }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        let size = DisplayFrameOutput.scaledSize(
            width: CGFloat(display.width) * CGFloat(filter.pointPixelScale),
            height: CGFloat(display.height) * CGFloat(filter.pointPixelScale)
        )
        let configuration = SCStreamConfiguration()
        configuration.width = size.width
        configuration.height = size.height
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        configuration.queueDepth = 3
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.colorSpaceName = CGColorSpace.sRGB
        configuration.captureDynamicRange = .SDR
        configuration.showsCursor = false
        configuration.capturesAudio = false
        configuration.captureMicrophone = false

        do {
            let session = try DisplayStream(filter: filter, configuration: configuration) {
                [weak self] frame in
                guard let self, self.generation == token, self.capture != nil else { return }
                guard self.checkAvailability() else { return }
                // A blocked main thread must not release a backlog of old observations.
                guard (0...3).contains(Date().timeIntervalSince(frame.timestamp)) else { return }
                if let previous = self.lastFrameTimestamp, frame.timestamp <= previous { return }
                self.lastFrameTimestamp = frame.timestamp
                self.lastFrameAt = .now
                // start() must complete before frames reach its caller.
                if self.starting == nil { onFrame(frame) }
            } onLoss: { [weak self] in
                guard let self, self.generation == token else { return }
                self.end(with: CaptureFailure("Display capture was interrupted."), notifyLoss: true)
            }
            capture = session
            lastFrameAt = .now
            SCContentSharingPicker.shared.setConfiguration(pickerConfiguration, for: session.stream)
            session.stream.startCapture { [weak self] error in
                Task { @MainActor in
                    guard let self, self.generation == token, self.capture === session else {
                        // A start can finish after stopCapture; stop that exact old stream again.
                        session.stop()
                        return
                    }
                    if let error {
                        self.end(with: error, notifyLoss: true)
                        return
                    }
                    guard self.checkAvailability() else { return }
                    let continuation = self.starting
                    self.starting = nil
                    continuation?.resume()
                }
            }
        } catch {
            end(with: error, notifyLoss: true)
        }
    }

    private var observationIsAvailable: Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
              session[kCGSessionOnConsoleKey as String] as? Bool == true,
              session["CGSSessionScreenIsLocked"] as? Bool != true else { return false }
        if let displayID = selectedDisplayID {
            return CGDisplayIsOnline(displayID) != 0
                && CGDisplayIsActive(displayID) != 0 && CGDisplayIsAsleep(displayID) == 0
        }
        return NSScreen.screens.contains { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return false }
            return CGDisplayIsAsleep(number.uint32Value) == 0
        }
    }

    @discardableResult
    private func checkAvailability() -> Bool {
        guard observationIsAvailable, CGPreflightScreenCaptureAccess() else {
            end(with: CaptureFailure("Screen access was lost. Choose the display again to resume."), notifyLoss: true)
            return false
        }
        return true
    }

    private func monitor(token: UUID) {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.willSleepNotification,
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification,
        ] {
            observe(workspace, name: name, token: token, immediateLoss: true)
        }
        // Lock has no dedicated public NSWorkspace notification. Combine this best-effort system
        // notification with the session check, sleep notifications, stream status, and watchdog.
        observe(DistributedNotificationCenter.default(), name: .init("com.apple.screenIsLocked"),
                token: token, immediateLoss: true)
        observe(.default, name: NSApplication.didChangeScreenParametersNotification,
                token: token, immediateLoss: false)
        watchdog = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self, self.generation == token, self.checkAvailability() else { return }
                if let lastFrameAt = self.lastFrameAt, lastFrameAt.duration(to: .now) > .seconds(8) {
                    self.end(with: CaptureFailure("The display stopped delivering recent frames."), notifyLoss: true)
                    return
                }
            }
        }
    }

    private func observe(_ center: NotificationCenter, name: Notification.Name, token: UUID, immediateLoss: Bool) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                if immediateLoss {
                    self.end(with: CaptureFailure("Screen observation was suspended."), notifyLoss: true)
                } else {
                    self.checkAvailability()
                }
            }
        }
        observers.append((center, observer))
    }

    private func end(with error: any Error, notifyLoss: Bool) {
        generation = UUID()
        let pendingPick = picking
        let pendingStart = starting
        let loss = notifyLoss && pendingStart == nil ? onLoss : nil
        picking = nil
        starting = nil
        onLoss = nil
        selectedDisplayID = nil
        lastFrameAt = nil
        lastFrameTimestamp = nil
        watchdog?.cancel()
        watchdog = nil
        for (center, observer) in observers { center.removeObserver(observer) }
        observers.removeAll()
        if let observer = pickerObserver {
            let picker = SCContentSharingPicker.shared
            // There is no picker-dismiss API; deactivate it and retire this attempt's observer.
            picker.isActive = false
            picker.remove(observer)
            pickerObserver = nil
        }
        capture?.stop()
        capture = nil
        pendingPick?.resume(throwing: error)
        pendingStart?.resume(throwing: error)
        loss?()
    }
}

// The framework returns an immutable snapshot on an unspecified queue; only MainActor reads it.
private struct ReadOnlyShareableContent: @unchecked Sendable {
    let value: SCShareableContent
    init(_ value: SCShareableContent) { self.value = value }
}

private final class DisplayPickerObserver: NSObject, SCContentSharingPickerObserver, Sendable {
    enum Event: Sendable {
        case selected(CGDirectDisplayID?, ObjectIdentifier?)
        case cancelled
        case failed(any Error)
    }

    private let receive: @MainActor @Sendable (Event) -> Void
    init(receive: @escaping @MainActor @Sendable (Event) -> Void) { self.receive = receive }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in receive(.cancelled) }
    }

    func contentSharingPicker(
        _ picker: SCContentSharingPicker,
        didUpdateWith filter: SCContentFilter,
        for stream: SCStream?
    ) {
        let displays = filter.includedDisplays
        let displayID = filter.style == .display && displays.count == 1 ? displays.first?.displayID : nil
        let streamID = stream.map(ObjectIdentifier.init)
        Task { @MainActor in receive(.selected(displayID, streamID)) }
    }

    func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        Task { @MainActor in receive(.failed(error)) }
    }
}
#endif

@MainActor
final class DisplayStream {
    let stream: SCStream
    private let output: DisplayFrameOutput

    init(
        filter: SCContentFilter,
        configuration: SCStreamConfiguration,
        onFrame: @escaping @MainActor @Sendable (Frame) -> Void,
        onLoss: @escaping @MainActor @Sendable () -> Void
    ) throws {
        output = DisplayFrameOutput(onFrame: onFrame, onLoss: onLoss)
        stream = SCStream(filter: filter, configuration: configuration, delegate: output)
        try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: output.queue)
    }

    func stop() {
        output.stop()
        try? stream.removeStreamOutput(output, type: .screen)
        stream.stopCapture(completionHandler: nil)
    }

    #if os(iOS)
    func setSampling(_ enabled: Bool) { output.setSampling(enabled) }
    #endif
}

// Encoder/cache state belongs to queue; the locked delivery slot bounds work waiting for MainActor.
final class DisplayFrameOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "OpenNag.display-frames", qos: .utility)
    #if os(iOS)
    // Background execution cannot rely on GPU command submission.
    private let context = CIContext(options: [.cacheIntermediates: false, .useSoftwareRenderer: true])
    private var sampling = false
    private var deferred: CMSampleBuffer?

    func setSampling(_ enabled: Bool) {
        queue.async {
            self.sampling = enabled
            self.deferred = nil
            self.cached = nil
            self.lastEmitted = nil
        }
    }
    #else
    private let context = CIContext(options: [.cacheIntermediates: false])
    #endif
    private let onFrame: @MainActor @Sendable (Frame) -> Void
    private let onLoss: @MainActor @Sendable () -> Void
    private let pendingFrame = Mutex((frame: Frame?.none, stopped: false))
    private var stopped: Bool { pendingFrame.withLock { $0.stopped } }
    private var cached: Frame?
    private var lastEmitted: ContinuousClock.Instant?

    init(
        onFrame: @escaping @MainActor @Sendable (Frame) -> Void,
        onLoss: @escaping @MainActor @Sendable () -> Void
    ) {
        self.onFrame = onFrame
        self.onLoss = onLoss
    }

    func stop() {
        pendingFrame.withLock {
            $0.stopped = true
            $0.frame = nil
        }
        queue.async {
            self.cached = nil
            self.lastEmitted = nil
            #if os(iOS)
            self.deferred = nil
            #endif
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        reportLoss()
    }

    func streamDidBecomeInactive(_ stream: SCStream) {
        reportLoss()
    }

    private func reportLoss() {
        stop()
        Task { @MainActor in onLoss() }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen else { return }
        consume(sampleBuffer)
    }

    private func consume(_ sampleBuffer: CMSampleBuffer) {
        guard !stopped, sampleBuffer.isValid else { return }
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let rawStatus = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: rawStatus) else {
            reportLoss()
            return
        }
        switch status {
        case .blank, .suspended, .stopped:
            cached = nil
            reportLoss()
            return
        case .complete, .idle, .started:
            break
        @unknown default:
            reportLoss()
            return
        }
        let now = ContinuousClock.now
        #if os(iOS)
        guard sampling else { return }
        // iOS has no minimumFrameInterval. Keep at most one changed frame so
        // an idle callback after a burst can't refresh the previous scene.
        if status != .idle { deferred = sampleBuffer }
        if let lastEmitted, lastEmitted.duration(to: now) < .seconds(1) { return }
        let source = deferred
        deferred = nil
        #else
        let source = status == .idle ? nil : sampleBuffer
        #endif
        let timestamp: Date
        let frame: Frame
        if let source {
            // If a changed frame is dropped, subsequent idle callbacks cannot refresh older pixels.
            cached = nil
            guard source.dataReadiness == .ready, let pixels = source.imageBuffer else { return }
            #if os(iOS)
            let info = CMSampleBufferGetSampleAttachmentsArray(source, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]]
            let orientation = (info?.first?[.videoOrientation] as? UInt32).flatMap(CGImagePropertyOrientation.init(rawValue:)) ?? .up
            timestamp = .now
            #else
            let orientation = CGImagePropertyOrientation.up
            let age = CMTimeGetSeconds(CMTimeSubtract(CMClockGetTime(CMClockGetHostTimeClock()),
                                                    source.presentationTimeStamp))
            guard age.isFinite, (-1...3).contains(age) else { return }
            timestamp = Date(timeIntervalSinceNow: -max(0, age))
            #endif
            do {
                frame = try autoreleasepool { try encode(pixels, timestamp: timestamp, orientation: orientation) }
            } catch {
                reportLoss()
                return
            }
            cached = frame
        } else {
            if let lastEmitted, lastEmitted.duration(to: now) < .milliseconds(950) { return }
            // Only a new idle callback can confirm the screen is unchanged.
            guard let cached else { return }
            frame = Frame(timestamp: .now, jpeg: cached.jpeg, thumbnail: cached.thumbnail)
        }
        lastEmitted = now
        let scheduleDelivery = pendingFrame.withLock { pending in
            guard !pending.stopped else { return false }
            let schedule = pending.frame == nil
            pending.frame = frame
            return schedule
        }
        guard scheduleDelivery else { return }
        Task { @MainActor in
            let latest = pendingFrame.withLock { pending in
                defer { pending.frame = nil }
                return pending.stopped ? nil : pending.frame
            }
            if let latest { onFrame(latest) }
        }
    }

    static func scaledSize(width: CGFloat, height: CGFloat) -> (width: Int, height: Int) {
        let scale = min(1, 1600 / max(1, width, height))
        return (max(1, Int((width * scale).rounded())), max(1, Int((height * scale).rounded())))
    }

    func encode(_ pixels: CVPixelBuffer, timestamp: Date, orientation: CGImagePropertyOrientation = .up) throws -> Frame {
        let image = CIImage(cvPixelBuffer: pixels).oriented(orientation)
        let size = Self.scaledSize(width: image.extent.width, height: image.extent.height)
        let scaled = image.transformed(by: CGAffineTransform(
            scaleX: CGFloat(size.width) / image.extent.width,
            y: CGFloat(size.height) / image.extent.height
        ))
        guard let rgb = CGColorSpace(name: CGColorSpace.sRGB),
              let cgImage = context.createCGImage(
                scaled, from: CGRect(x: 0, y: 0, width: size.width, height: size.height),
                format: .RGBA8, colorSpace: rgb
              ) else { throw CaptureFailure("Unable to convert a captured frame.") }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CaptureFailure("Unable to create a JPEG encoder.") }
        CGImageDestinationAddImage(destination, cgImage, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CaptureFailure("Unable to encode a captured frame.") }
        var thumbnail = [UInt8](repeating: 0, count: 16 * 16)
        let drawn = thumbnail.withUnsafeMutableBytes { bytes in
            guard let grayscale = CGContext(
                data: bytes.baseAddress, width: 16, height: 16, bitsPerComponent: 8,
                bytesPerRow: 16, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            grayscale.interpolationQuality = .medium
            grayscale.draw(cgImage, in: CGRect(x: 0, y: 0, width: 16, height: 16))
            return true
        }
        guard drawn else { throw CaptureFailure("Unable to sample a captured frame.") }
        return Frame(timestamp: timestamp, jpeg: data as Data, thumbnail: thumbnail)
    }
}
#endif
