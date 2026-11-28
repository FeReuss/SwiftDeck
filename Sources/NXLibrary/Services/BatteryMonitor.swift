import Foundation
import GameController
import IOKit.ps
import NXLibraryCore

/// The batteries the status items show: the Mac's own (IOKit power sources; nil on a Mac without one) and the
/// connected controller's (nil for a wired pad or one that reports none). Each is read again when macOS or the
/// controller reports a change and, besides, every 30 seconds, so the figure never depends on a view being
/// redrawn.
@MainActor
final class BatteryMonitor: ObservableObject {
    static let shared = BatteryMonitor()

    @Published private(set) var mac: BatteryStatus?
    @Published private(set) var controller: BatteryStatus?

    private var timer: Timer?
    private var powerSource: CFRunLoopSource?
    private var observers: [NSObjectProtocol] = []
    private var batteryWatch: [NSKeyValueObservation] = []

    private init() {
        refresh()
        // macOS calls back on the main run loop when a power source changes (plugged in, a percent less).
        let callback: IOPowerSourceCallbackType = { _ in
            MainActor.assumeIsolated { BatteryMonitor.shared.readMac() }
        }
        if let source = IOPSNotificationCreateRunLoopSource(callback, nil)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            powerSource = source
        }
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect, .GCControllerDidBecomeCurrent] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { BatteryMonitor.shared.watchController() }
            })
        }
        watchController()
        let timer = Timer(timeInterval: 30, repeats: true) { _ in
            MainActor.assumeIsolated { BatteryMonitor.shared.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func refresh() {
        readMac()
        readController()
    }

    private func readMac() {
        let status = Self.macBattery()
        if status != mac { mac = status }
    }

    private func readController() {
        let status = Self.controllerBattery()
        if status != controller { controller = status }
    }

    /// Follows the current controller's battery as it reports changes.
    private func watchController() {
        batteryWatch = []
        if let battery = Self.currentController?.battery {
            let changed: @Sendable (GCDeviceBattery, Any) -> Void = { _, _ in
                Task { @MainActor in BatteryMonitor.shared.readController() }
            }
            batteryWatch = [battery.observe(\.batteryLevel, changeHandler: changed),
                            battery.observe(\.batteryState, changeHandler: changed)]
        }
        readController()
    }

    private static var currentController: GCController? { GCController.current ?? GCController.controllers().first }

    private static func controllerBattery() -> BatteryStatus? {
        guard let battery = currentController?.battery, battery.batteryState != .unknown else { return nil }
        return BatteryStatus(level: Int((battery.batteryLevel * 100).rounded()),
                             pluggedIn: battery.batteryState != .discharging)
    }

    /// The internal battery's charge and whether the adapter is plugged in; nil on a Mac without a battery.
    private static func macBattery() -> BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            return BatteryStatus(current: description[kIOPSCurrentCapacityKey] as? Int,
                                 maximum: description[kIOPSMaxCapacityKey] as? Int,
                                 pluggedIn: description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}
