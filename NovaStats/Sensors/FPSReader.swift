import Foundation

// frames that reached the screen, counted by the display hardware. for a full
// screen game that's its fps, up to the screen's refresh rate. IOReport hands
// these numbers to any app, so there's no permission to ask for
final class FPSReader {
    private typealias InGroup = @convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFMutableDictionary>?
    private typealias Merge = @convention(c) (CFMutableDictionary, CFDictionary, CFTypeRef?) -> Void
    private typealias Subscribe = @convention(c) (UnsafeRawPointer?, CFMutableDictionary, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, UInt64, CFTypeRef?) -> OpaquePointer?
    private typealias Samples = @convention(c) (OpaquePointer, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias Delta = @convention(c) (CFDictionary, CFDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias Name = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias Value = @convention(c) (CFDictionary, Int32) -> Int64

    private struct Source {
        var subscription: OpaquePointer
        var channels: CFMutableDictionary
        var samples: Samples
        var delta: Delta
        var group: Name
        var value: Value
    }

    private lazy var source = FPSReader.open()
    private var last: (sample: CFDictionary, time: TimeInterval)?

    // frames a second since the last call, nil on the first one
    func read() -> Double? {
        guard let source, let sample = source.samples(source.subscription, source.channels, nil)?.takeRetainedValue() else { return nil }
        let time = ProcessInfo.processInfo.systemUptime
        let before = last
        last = (sample, time)
        guard let before, time - before.time < 5, time - before.time > 0.1,
              let delta = source.delta(before.sample, sample, nil)?.takeRetainedValue() as NSDictionary?,
              let channels = delta["IOReportChannels"] as? [NSDictionary] else { return nil }

        // one group per screen, the busiest one is showing the game
        var frames: [String: Int64] = [:]
        for channel in channels {
            guard let screen = source.group(channel)?.takeUnretainedValue() as String? else { continue }
            frames[screen, default: 0] += max(source.value(channel, 0), 0)
        }
        guard let most = frames.values.max() else { return nil }
        return Double(most) / (time - before.time)
    }

    private static func open() -> Source? {
        guard let lib = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW) else { return nil }
        func find<T>(_ name: String, _ type: T.Type) -> T? {
            dlsym(lib, name).map { unsafeBitCast($0, to: type) }
        }
        guard let inGroup = find("IOReportCopyChannelsInGroup", InGroup.self),
              let merge = find("IOReportMergeChannels", Merge.self),
              let subscribe = find("IOReportCreateSubscription", Subscribe.self),
              let samples = find("IOReportCreateSamples", Samples.self),
              let delta = find("IOReportCreateSamplesDelta", Delta.self),
              let group = find("IOReportChannelGetGroup", Name.self),
              let value = find("IOReportSimpleGetIntegerValue", Value.self) else { return nil }

        // the built-in screen, then the external ones
        var wanted: CFMutableDictionary?
        for screen in ["DCP", "DCPEXT"] + (0..<8).map({ "DCPEXT\($0)" }) {
            guard let found = inGroup(screen as CFString, "swap" as CFString, 0, 0, 0)?.takeRetainedValue() else { continue }
            if let wanted { merge(wanted, found, nil) } else { wanted = found }
        }
        var made: Unmanaged<CFMutableDictionary>?
        guard let wanted, let subscription = subscribe(nil, wanted, &made, 0, nil),
              let channels = made?.takeRetainedValue() else { return nil }
        return Source(subscription: subscription, channels: channels, samples: samples, delta: delta, group: group, value: value)
    }
}
