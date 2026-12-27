import Foundation
import IOKit

// who keeps the graphics chip busy, and what that costs. apple silicon only
final class GPUApps {
    struct Use {
        var time: [pid_t: Double] = [:] // seconds of gpu work since the last look
        var joules = 0.0
    }

    private var last: [UInt64: UInt64] = [:]
    private var first = true
    private let energy = GPUEnergy()

    func read() -> Use {
        var use = Use()
        var now: [UInt64: UInt64] = [:]
        var chips: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AGXAccelerator"), &chips) == KERN_SUCCESS else { return use }
        defer { IOObjectRelease(chips) }
        while case let chip = IOIteratorNext(chips), chip != 0 {
            defer { IOObjectRelease(chip) }
            // every app that draws has a few connections to the chip
            var clients: io_iterator_t = 0
            guard IORegistryEntryGetChildIterator(chip, kIOServicePlane, &clients) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(clients) }
            while case let client = IOIteratorNext(clients), client != 0 {
                defer { IOObjectRelease(client) }
                guard let work = IORegistryEntryCreateCFProperty(client, "AppUsage" as CFString, nil, 0)?.takeRetainedValue() as? [[String: Any]],
                      let creator = IORegistryEntryCreateCFProperty(client, "IOUserClientCreator" as CFString, nil, 0)?.takeRetainedValue() as? String,
                      let pid = pid_t(creator.dropFirst(4).prefix { $0.isNumber }) else { continue } // "pid 512, Safari"
                var id: UInt64 = 0
                IORegistryEntryGetRegistryEntryID(client, &id)
                let total = work.reduce(UInt64(0)) { $0 + (($1["accumulatedGPUTime"] as? NSNumber)?.uint64Value ?? 0) }
                now[id] = total
                let before = last[id] ?? 0
                if !first, total > before { use.time[pid, default: 0] += Double(total - before) / 1e9 }
            }
        }
        use.joules = energy.read()
        last = now
        first = false
        return use
    }
}

// the chip counts its own energy. the library isn't public, so without it the
// number is simply zero
private final class GPUEnergy {
    private typealias Copy = @convention(c) (CFString, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFMutableDictionary>?
    private typealias Subscribe = @convention(c) (UnsafeRawPointer?, CFMutableDictionary, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, UInt64, CFTypeRef?) -> Unmanaged<AnyObject>?
    private typealias Sample = @convention(c) (AnyObject, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias Text = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias Value = @convention(c) (CFDictionary, Int32) -> Int64

    private var sample: Sample?
    private var value: Value?
    private var unit: Text?
    private var subscription: AnyObject?
    private var channels: CFMutableDictionary?
    private var last: Double?

    init() {
        guard let lib = dlopen("/usr/lib/libIOReport.dylib", RTLD_LAZY) else { return }
        func load<T>(_ name: String, _ type: T.Type) -> T? { dlsym(lib, name).map { unsafeBitCast($0, to: type) } }
        guard let copy = load("IOReportCopyChannelsInGroup", Copy.self),
              let subscribe = load("IOReportCreateSubscription", Subscribe.self),
              let name = load("IOReportChannelGetChannelName", Text.self),
              let all = copy("Energy Model" as CFString, nil, 0, 0, 0)?.takeRetainedValue() as NSMutableDictionary?,
              let list = all["IOReportChannels"] as? [NSDictionary] else { return }
        all["IOReportChannels"] = list.filter { name($0)?.takeUnretainedValue() as String? == "GPU Energy" }
        var ready: Unmanaged<CFMutableDictionary>?
        subscription = subscribe(nil, all, &ready, 0, nil)?.takeRetainedValue()
        channels = ready?.takeRetainedValue()
        sample = load("IOReportCreateSamples", Sample.self)
        value = load("IOReportSimpleGetIntegerValue", Value.self)
        unit = load("IOReportChannelGetUnitLabel", Text.self)
    }

    // joules since the last call
    func read() -> Double {
        guard let subscription, let channels, let sample, let value, let unit,
              let now = sample(subscription, channels, nil)?.takeRetainedValue() as NSDictionary?,
              let list = now["IOReportChannels"] as? [NSDictionary] else { return 0 }
        var total = 0.0
        for channel in list {
            let scale: Double = switch (unit(channel)?.takeUnretainedValue() as String? ?? "").trimmingCharacters(in: .whitespaces) {
            case "mJ": 1e-3
            case "uJ": 1e-6
            case "nJ": 1e-9
            default: 0
            }
            total += Double(value(channel, 0)) * scale
        }
        defer { last = total }
        guard let last, total >= last else { return 0 }
        return total - last
    }
}
