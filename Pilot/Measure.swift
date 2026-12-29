// Measure only OpenNag's process. Excludes WindowServer, any remote inference and wall power.
import AppKit

func usage(_ pid: pid_t) -> rusage_info_v6 {
    var info = rusage_info_v6()
    let result = withUnsafeMutablePointer(to: &info) {
        proc_pid_rusage(pid, RUSAGE_INFO_V6, UnsafeMutableRawPointer($0).assumingMemoryBound(to: rusage_info_t?.self))
    }
    guard result == 0 else { fatalError("Could not sample OpenNag") }
    return info
}

guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "org.opennag.OpenNag").first?.processIdentifier else {
    print("Open OpenNag first.")
    exit(1)
}
let initial = usage(pid)
let start = ProcessInfo.processInfo.systemUptime
var peak = initial.ri_phys_footprint
var last = initial
for _ in 0..<60 {
    Thread.sleep(forTimeInterval: 1)
    last = usage(pid)
    precondition(last.ri_proc_start_abstime == initial.ri_proc_start_abstime)
    peak = max(peak, last.ri_phys_footprint)
}
let elapsed = ProcessInfo.processInfo.systemUptime - start
var timebase = mach_timebase_info_data_t()
mach_timebase_info(&timebase)
let cpu = Double(last.ri_user_time + last.ri_system_time - initial.ri_user_time - initial.ri_system_time)
    * Double(timebase.numer) / Double(timebase.denom) / 1e9
print(String(format: "%.2f s; CPU time %.3f s (%.2f%% of one core); peak sampled footprint %.2f MiB",
             elapsed, cpu, cpu / elapsed * 100, Double(peak) / 1_048_576))
if last.ri_energy_nj > initial.ri_energy_nj {
    let joules = Double(last.ri_energy_nj - initial.ri_energy_nj) / 1e9
    print(String(format: "Process energy estimate %.4f J; mean %.3f mW", joules, joules / elapsed * 1000))
} else {
    print("Process energy counter unavailable or unchanged")
}
