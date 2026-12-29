import Foundation

// Only aggregate counters leave the frame callback. No images, keychain or network.
struct CaptureTrial {
    private let start = ProcessInfo.processInfo.systemUptime
    private let initialEnergy = energy()
    private var last: TimeInterval = 0
    private var maxGap: TimeInterval = 0
    private(set) var count = 0

    mutating func record() {
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        maxGap = max(maxGap, elapsed - last)
        last = elapsed
        count += 1
    }

    func summary() -> String {
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        let gap = max(maxGap, elapsed - last)
        var text = String(format: "Local test: %d frames in %.1f s · longest gap %.1f s.", count, elapsed, gap)
        if let initialEnergy, let final = Self.energy(), final > initialEnergy, elapsed > 0 {
            text += String(format: " Estimated process power: %.2f mW.", Double(final - initialEnergy) / elapsed / 1e6)
        }
        return text
    }

    private static func energy() -> UInt64? {
        var info = rusage_info_v6()
        let result = withUnsafeMutablePointer(to: &info) {
            proc_pid_rusage(getpid(), RUSAGE_INFO_V6, UnsafeMutableRawPointer($0).assumingMemoryBound(to: rusage_info_t?.self))
        }
        return result == 0 ? info.ri_energy_nj : nil
    }
}
