#if canImport(ScreenCaptureKit)
import ScreenCaptureKit
import Foundation

/// One picker and stream per explicit consent. Late callbacks cannot start a replacement stream.
@MainActor
final class DeviceCapture: NSObject, SCContentSharingPickerObserver {
    private let picker = SCContentSharingPicker.shared
    private var display: DisplayStream?
    private var stopped = false
    private let frame: @MainActor (Frame) -> Void
    private let ended: @MainActor (String) -> Void
    private let started: @MainActor () -> Void

    init(frame: @escaping @MainActor (Frame) -> Void, started: @escaping @MainActor () -> Void,
         ended: @escaping @MainActor (String) -> Void) {
        self.frame = frame
        self.started = started
        self.ended = ended
    }

    func present() {
        guard picker.isAvailable else {
            ended("Screen sharing is unavailable on this device.")
            return
        }
        var config = SCContentSharingPickerConfiguration()
        config.showsMicrophoneControl = false
        config.showsCameraControl = false
        picker.defaultConfiguration = config
        picker.add(self)
        picker.isActive = true
        picker.present()
    }

    func setSampling(_ enabled: Bool) { display?.setSampling(enabled) }

    func stop() {
        guard !stopped else { return }
        stopped = true
        picker.remove(self)
        picker.isActive = false
        display?.stop()
        display = nil
    }

    // The picker delivers an immutable selection on an unspecified queue.
    private struct Selection: @unchecked Sendable {
        let filter: SCContentFilter
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter,
                                         for stream: SCStream?) {
        let selected = Selection(filter: filter)
        let changed = stream != nil
        Task { @MainActor [weak self] in
            guard let self, !stopped else { return }
            guard display == nil, !changed, selected.filter.style == .display else {
                ended("Choose the entire display to start a new session.")
                return
            }
            start(selected.filter)
        }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor [weak self] in self?.ended("Screen sharing cancelled.") }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        Task { @MainActor [weak self] in self?.ended("Couldn’t open the system sharing picker.") }
    }

    private func start(_ filter: SCContentFilter) {
        let config = SCStreamConfiguration()
        config.capturesAudio = false
        let rect = filter.contentRect
        let scale = CGFloat(filter.pointPixelScale)
        if rect.width > 0, rect.height > 0, scale > 0 {
            let size = DisplayFrameOutput.scaledSize(width: rect.width * scale, height: rect.height * scale)
            // iOS chooses the pixel format, which may use 4:2:0 chroma subsampling.
            config.width = max(2, size.width / 2 * 2)
            config.height = max(2, size.height / 2 * 2)
        }
        do {
            let session = try DisplayStream(filter: filter, configuration: config, onFrame: frame) { [weak self] in
                self?.ended("Screen sharing ended or was interrupted.")
            }
            display = session
            session.stream.startCapture { [weak self] error in
                Task { @MainActor in
                    guard let self, self.display === session, !self.stopped else {
                        session.stop()
                        return
                    }
                    if let error {
                        self.ended("Couldn’t start screen sharing (code \((error as NSError).code)).")
                    } else {
                        self.started()
                    }
                }
            }
        } catch {
            ended("Couldn’t attach the screen output.")
        }
    }
}
#endif
