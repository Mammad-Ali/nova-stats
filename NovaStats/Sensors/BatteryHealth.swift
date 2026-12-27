import Foundation

extension BatteryReader {
    // the health macOS shows in its settings. it keeps that number for its own
    // tools, so ask one of them, which takes about 0.06 seconds
    static func askHealth() -> Double? {
        let tool = Process(), out = Pipe()
        tool.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        tool.arguments = ["-json", "SPPowerDataType"]
        tool.standardOutput = out
        tool.standardError = FileHandle.nullDevice
        guard (try? tool.run()) != nil else { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        tool.waitUntilExit()

        let report = try? JSONSerialization.jsonObject(with: data) as? [String: [[String: Any]]]
        let health = report?["SPPowerDataType"]?.lazy.compactMap { $0["sppower_battery_health_info"] as? [String: Any] }.first
        guard let text = health?["sppower_battery_health_maximum_capacity"] as? String,
              let percent = Double(text.filter(\.isNumber)), (1...100).contains(percent) else { return nil }
        return percent / 100
    }
}
