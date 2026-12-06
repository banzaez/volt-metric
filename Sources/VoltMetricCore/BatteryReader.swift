import Foundation
import IOKit
import IOKit.ps

/// Read-only IOKit interface for reading `AppleSmartBattery` telemetry.
public final class BatteryReader: Sendable {
    public init() {}

    public func readSnapshot(now: Date = Date()) -> BatterySnapshot? {
        let matching = IOServiceMatching("AppleSmartBattery")
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != IO_OBJECT_NULL else {
            return nil
        }
        defer { IOObjectRelease(service) }

        var propertiesRef: Unmanaged<CFMutableDictionary>?
        let result = IORegistryEntryCreateCFProperties(service, &propertiesRef, kCFAllocatorDefault, 0)
        guard result == KERN_SUCCESS, let properties = propertiesRef?.takeRetainedValue() as? [String: Any] else {
            return nil
        }

        return BatteryParser.parse(properties: properties, now: now)
    }
}

/// Observes system power source changes (AC plug/unplug, battery state transitions) via IOKit.
@MainActor
public final class PowerSourceWatcher {
    nonisolated(unsafe) private var runLoopSource: CFRunLoopSource?
    private let onChange: @MainActor () -> Void

    public init(onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        start()
    }

    deinit {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    public func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
    }

    private func start() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ contextPtr in
            guard let contextPtr else { return }
            let watcher = Unmanaged<PowerSourceWatcher>.fromOpaque(contextPtr).takeUnretainedValue()
            Task { @MainActor [weak watcher] in
                watcher?.onChange()
            }
        }, context)?.takeRetainedValue() else {
            return
        }

        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }
}
