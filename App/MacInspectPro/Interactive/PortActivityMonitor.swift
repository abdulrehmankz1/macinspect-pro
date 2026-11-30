import AppKit
import CoreWLAN
import DiskArbitration
import IOKit
import IOKit.ps

/// A timestamped hardware event observed while the Ports screen is visible.
struct PortEvent: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable {
        case usb, thunderbolt, volume, display, power, wifi

        var systemImage: String {
            switch self {
            case .usb: "cable.connector"
            case .thunderbolt: "bolt.horizontal"
            case .volume: "sdcard"
            case .display: "display.2"
            case .power: "powerplug"
            case .wifi: "wifi"
            }
        }
    }

    let id = UUID()
    let date: Date
    let kind: Kind
    let isConnect: Bool
    let title: String
    let detail: String?
    /// USB `Device Speed` code (3 = 5 Gb/s, 4 = 10 Gb/s, 5 = 20 Gb/s).
    var usbSpeedCode: Int?
    /// nil when the volume's device could not be identified.
    var isBuiltInSDReader: Bool?

    var summary: String { "\(title) at \(InteractiveTime.clock(date))" }
}

/// Listens for USB/Thunderbolt, volume, display, power and Wi-Fi changes while the Ports screen is visible.
@MainActor
final class PortActivityMonitor: NSObject, ObservableObject {
    struct PowerState: Equatable, Sendable {
        var externalConnected = false
        var isCharging: Bool?
        var watts: Int?
        var adapterName: String?
        var batteryPercent: Int?
    }

    struct WiFiState: Equatable, Sendable {
        var interfaceName: String?
        var poweredOn = false
        var rssi: Int?
        var transmitRateMbps: Double?
    }

    struct ScreenSummary: Hashable, Sendable {
        let id: CGDirectDisplayID
        let name: String
        let isBuiltIn: Bool
        let resolution: String
    }

    @Published private(set) var events: [PortEvent] = []
    @Published private(set) var isMonitoring = false
    @Published private(set) var power: PowerState?
    @Published private(set) var wifi: WiFiState?
    @Published private(set) var screens: [ScreenSummary] = []
    @Published private(set) var thunderboltSwitchesAtStart = 0
    @Published private(set) var portCaptures: [Int: PortEvent] = [:]
    @Published private(set) var armedPort: Int?
    @Published var portCount = 2

    private var notificationPort: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []
    private var retainedSelf: Unmanaged<PortActivityMonitor>?
    private var pollTask: Task<Void, Never>?
    private var deviceNames: [UInt64: String] = [:]

    // MARK: Lifecycle

    func start() {
        guard !isMonitoring else { return }
        isMonitoring = true
        screens = Self.currentScreens()
        power = Self.readPower()
        wifi = Self.readWiFi()
        startIOKitNotifications()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenParametersChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(volumeMounted(_:)), name: NSWorkspace.didMountNotification, object: nil)
        workspace.addObserver(self, selector: #selector(volumeUnmounted(_:)), name: NSWorkspace.didUnmountNotification, object: nil)
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard !Task.isCancelled else { return }
                self?.poll()
            }
        }
    }

    func stop() {
        guard isMonitoring else { return }
        isMonitoring = false
        armedPort = nil
        pollTask?.cancel()
        pollTask = nil
        NotificationCenter.default.removeObserver(self, name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        for iterator in iterators { IOObjectRelease(iterator) }
        iterators.removeAll()
        if let notificationPort { IONotificationPortDestroy(notificationPort) }
        notificationPort = nil
        retainedSelf?.release()
        retainedSelf = nil
    }

    func clearLog() {
        events.removeAll()
        portCaptures.removeAll()
        armedPort = nil
    }

    // MARK: Per-port capture

    /// The next USB, Thunderbolt, display or charger connection is assigned to this port.
    func arm(port: Int) {
        armedPort = armedPort == port ? nil : port
    }

    func clearCapture(port: Int) {
        portCaptures[port] = nil
    }

    // MARK: IOKit

    private func startIOKitNotifications() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notificationPort = port
        if let source = IONotificationPortGetRunLoopSource(port)?.takeUnretainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        let retained = Unmanaged.passRetained(self)
        retainedSelf = retained
        let refcon = retained.toOpaque()
        addNotification(port, className: "IOUSBHostDevice", type: kIOFirstMatchNotification, callback: usbAttachedCallback, refcon: refcon, kind: .usb, attached: true)
        addNotification(port, className: "IOUSBHostDevice", type: kIOTerminatedNotification, callback: usbDetachedCallback, refcon: refcon, kind: .usb, attached: false)
        thunderboltSwitchesAtStart = addNotification(port, className: "IOThunderboltSwitch", type: kIOFirstMatchNotification, callback: thunderboltAttachedCallback, refcon: refcon, kind: .thunderbolt, attached: true)
        addNotification(port, className: "IOThunderboltSwitch", type: kIOTerminatedNotification, callback: thunderboltDetachedCallback, refcon: refcon, kind: .thunderbolt, attached: false)
    }

    /// Registers a notification and drains the initial iterator (devices already present are not logged); returns that count.
    @discardableResult
    private func addNotification(
        _ port: IONotificationPortRef,
        className: String,
        type: String,
        callback: IOServiceMatchingCallback,
        refcon: UnsafeMutableRawPointer,
        kind: PortEvent.Kind,
        attached: Bool
    ) -> Int {
        guard let matching = IOServiceMatching(className) else { return 0 }
        var iterator: io_iterator_t = 0
        guard IOServiceAddMatchingNotification(port, type, matching, callback, refcon, &iterator) == KERN_SUCCESS else { return 0 }
        iterators.append(iterator)
        return drain(iterator, kind: kind, attached: attached, isInitial: true)
    }

    @discardableResult
    fileprivate func drain(_ iterator: io_iterator_t, kind: PortEvent.Kind, attached: Bool, isInitial: Bool) -> Int {
        var count = 0
        var service = IOIteratorNext(iterator)
        while service != 0 {
            count += 1
            handle(service, kind: kind, attached: attached, isInitial: isInitial)
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        return count
    }

    private func handle(_ service: io_object_t, kind: PortEvent.Kind, attached: Bool, isInitial: Bool) {
        var entryID: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(service, &entryID)
        if !attached {
            let name = deviceNames.removeValue(forKey: entryID) ?? Self.registryName(service)
            guard !isInitial else { return }
            let label = kind == .usb ? "USB device" : "Thunderbolt device"
            append(PortEvent(date: Date(), kind: kind, isConnect: false, title: "\(label) '\(name)' detached", detail: nil))
            return
        }
        if kind == .usb {
            let name = Self.string(service, "USB Product Name") ?? Self.string(service, "kUSBProductString") ?? Self.registryName(service)
            deviceNames[entryID] = name
            guard !isInitial else { return }
            let vendor = Self.string(service, "USB Vendor Name") ?? Self.string(service, "kUSBVendorString")
            let speed = Self.int(service, "Device Speed") ?? Self.int(service, "USBSpeed")
            let location = Self.int(service, "locationID").map { String(format: "0x%08X", $0) }
            let detail = [vendor, speed.map(Self.speedName), location.map { "location \($0)" }].compactMap { $0 }.joined(separator: " · ")
            var event = PortEvent(date: Date(), kind: .usb, isConnect: true, title: "USB device '\(name)' attached", detail: detail.isEmpty ? nil : detail)
            event.usbSpeedCode = speed
            append(event)
        } else {
            let name = Self.string(service, "Device Model Name") ?? Self.registryName(service)
            deviceNames[entryID] = name
            guard !isInitial else { return }
            let vendor = Self.string(service, "Device Vendor Name")
            append(PortEvent(date: Date(), kind: .thunderbolt, isConnect: true, title: "Thunderbolt device '\(name)' connected", detail: vendor))
        }
    }

    nonisolated fileprivate static func dispatch(_ refcon: UnsafeMutableRawPointer?, _ iterator: io_iterator_t, kind: PortEvent.Kind, attached: Bool) {
        guard let refcon else { return }
        let monitor = Unmanaged<PortActivityMonitor>.fromOpaque(refcon).takeUnretainedValue()
        MainActor.assumeIsolated {
            _ = monitor.drain(iterator, kind: kind, attached: attached, isInitial: false)
        }
    }

    private static func property(_ service: io_object_t, _ key: String) -> AnyObject? {
        IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func string(_ service: io_object_t, _ key: String) -> String? {
        (property(service, key) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func int(_ service: io_object_t, _ key: String) -> Int? {
        (property(service, key) as? NSNumber)?.intValue
    }

    private static func registryName(_ service: io_object_t) -> String {
        var buffer = [CChar](repeating: 0, count: 128)
        guard IORegistryEntryGetName(service, &buffer) == KERN_SUCCESS else { return "Unknown device" }
        return buffer.withUnsafeBufferPointer { pointer in
            pointer.baseAddress.map { String(cString: $0) } ?? "Unknown device"
        }
    }

    private static func speedName(_ code: Int) -> String {
        switch code {
        case 0: "Low Speed (1.5 Mb/s)"
        case 1: "Full Speed (12 Mb/s)"
        case 2: "High Speed (480 Mb/s)"
        case 3: "SuperSpeed (5 Gb/s)"
        case 4: "SuperSpeed+ (10 Gb/s)"
        case 5: "SuperSpeed+ 20 Gb/s"
        default: "Speed code \(code)"
        }
    }

    // MARK: Volumes and displays

    @objc private func volumeMounted(_ notification: Notification) {
        guard let url = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL else { return }
        let volume = VolumeInspector.describe(url)
        guard !volume.isInternalDisk else { return }
        var event = PortEvent(date: Date(), kind: .volume, isConnect: true, title: "Volume '\(volume.name)' mounted", detail: volume.detail)
        event.isBuiltInSDReader = volume.isBuiltInSDReader
        append(event)
    }

    @objc private func volumeUnmounted(_ notification: Notification) {
        guard let url = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL else { return }
        append(PortEvent(date: Date(), kind: .volume, isConnect: false, title: "Volume '\(url.lastPathComponent)' ejected", detail: nil))
    }

    @objc private func screenParametersChanged(_ notification: Notification) {
        let updated = Self.currentScreens()
        let previousIDs = Set(screens.map(\.id))
        let updatedIDs = Set(updated.map(\.id))
        for screen in updated where !previousIDs.contains(screen.id) {
            append(PortEvent(date: Date(), kind: .display, isConnect: true, title: "Display '\(screen.name)' connected", detail: screen.resolution))
        }
        for screen in screens where !updatedIDs.contains(screen.id) {
            append(PortEvent(date: Date(), kind: .display, isConnect: false, title: "Display '\(screen.name)' disconnected", detail: nil))
        }
        screens = updated
    }

    private static func currentScreens() -> [ScreenSummary] {
        NSScreen.screens.compactMap { screen in
            guard let id = screen.inspectorDisplayID else { return nil }
            return ScreenSummary(id: id, name: screen.localizedName, isBuiltIn: screen.inspectorIsBuiltIn, resolution: screen.inspectorPixelSize)
        }
    }

    // MARK: Power and Wi-Fi polling

    private func poll() {
        let newPower = Self.readPower()
        if let old = power {
            if newPower.externalConnected != old.externalConnected {
                let title = newPower.externalConnected
                    ? "Power adapter connected\(newPower.watts.map { " (\($0) W)" } ?? "")"
                    : "Power adapter disconnected"
                append(PortEvent(date: Date(), kind: .power, isConnect: newPower.externalConnected, title: title, detail: newPower.adapterName))
            } else if newPower.isCharging != old.isCharging, let charging = newPower.isCharging {
                append(PortEvent(date: Date(), kind: .power, isConnect: false, title: charging ? "Battery started charging" : "Battery stopped charging", detail: newPower.batteryPercent.map { "\($0)%" }))
            }
        }
        power = newPower

        let newWiFi = Self.readWiFi()
        if let old = wifi, old.poweredOn != newWiFi.poweredOn || (old.rssi == nil) != (newWiFi.rssi == nil) {
            let title: String
            if !newWiFi.poweredOn {
                title = "Wi-Fi turned off"
            } else if let rssi = newWiFi.rssi {
                title = "Wi-Fi connected (\(rssi) dBm)"
            } else {
                title = "Wi-Fi on, not connected"
            }
            append(PortEvent(date: Date(), kind: .wifi, isConnect: newWiFi.rssi != nil, title: title, detail: newWiFi.interfaceName))
        }
        wifi = newWiFi
    }

    private static func readPower() -> PowerState {
        var state = PowerState()
        if let details = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any] {
            state.externalConnected = true
            state.watts = details["Watts"] as? Int
            state.adapterName = details["Name"] as? String
        }
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [AnyObject] {
            for source in sources {
                guard let description = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else { continue }
                if let sourceState = description["Power Source State"] as? String {
                    state.externalConnected = sourceState == "AC Power"
                }
                state.isCharging = description["Is Charging"] as? Bool
                state.batteryPercent = description["Current Capacity"] as? Int
            }
        }
        return state
    }

    private static func readWiFi() -> WiFiState {
        guard let interface = CWWiFiClient.shared().interface() else { return WiFiState() }
        let rssi = interface.rssiValue()
        let rate = interface.transmitRate()
        return WiFiState(
            interfaceName: interface.interfaceName,
            poweredOn: interface.powerOn(),
            rssi: rssi == 0 ? nil : rssi,
            transmitRateMbps: rate > 0 ? rate : nil
        )
    }

    // MARK: Log

    private func append(_ event: PortEvent) {
        events.insert(event, at: 0)
        if events.count > 200 { events.removeLast(events.count - 200) }
        let capturable: Set<PortEvent.Kind> = [.usb, .thunderbolt, .display, .power]
        guard event.isConnect, capturable.contains(event.kind), let port = armedPort else { return }
        portCaptures[port] = event
        armedPort = (1...max(portCount, 1)).first { $0 != port && portCaptures[$0] == nil }
    }
}

// IOKit C callbacks cannot capture context; the monitor arrives through the refcon.
private func usbAttachedCallback(_ refcon: UnsafeMutableRawPointer?, _ iterator: io_iterator_t) {
    PortActivityMonitor.dispatch(refcon, iterator, kind: .usb, attached: true)
}

private func usbDetachedCallback(_ refcon: UnsafeMutableRawPointer?, _ iterator: io_iterator_t) {
    PortActivityMonitor.dispatch(refcon, iterator, kind: .usb, attached: false)
}

private func thunderboltAttachedCallback(_ refcon: UnsafeMutableRawPointer?, _ iterator: io_iterator_t) {
    PortActivityMonitor.dispatch(refcon, iterator, kind: .thunderbolt, attached: true)
}

private func thunderboltDetachedCallback(_ refcon: UnsafeMutableRawPointer?, _ iterator: io_iterator_t) {
    PortActivityMonitor.dispatch(refcon, iterator, kind: .thunderbolt, attached: false)
}

/// Identifies a mounted volume's device through DiskArbitration (read-only).
private enum VolumeInspector {
    struct Description {
        let name: String
        let detail: String?
        let isInternalDisk: Bool
        let isBuiltInSDReader: Bool?
    }

    static func describe(_ url: URL) -> Description {
        let keys: Set<URLResourceKey> = [.volumeLocalizedNameKey, .volumeIsInternalKey, .volumeIsRemovableKey, .volumeTotalCapacityKey]
        let values = try? url.resourceValues(forKeys: keys)
        let name = values?.volumeLocalizedName ?? url.lastPathComponent
        var model: String?
        var deviceProtocol: String?
        var deviceInternal: Bool?
        if let session = DASessionCreate(kCFAllocatorDefault),
           let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, url as CFURL),
           let description = DADiskCopyDescription(disk) as? [String: Any] {
            model = (description[kDADiskDescriptionDeviceModelKey as String] as? String)?.trimmingCharacters(in: .whitespaces)
            deviceProtocol = description[kDADiskDescriptionDeviceProtocolKey as String] as? String
            deviceInternal = description[kDADiskDescriptionDeviceInternalKey as String] as? Bool
        }
        let isRemovable = values?.volumeIsRemovable ?? false
        let isInternalDisk = (values?.volumeIsInternal ?? false) && !isRemovable && deviceProtocol != "Secure Digital"
        var isSD: Bool?
        if model != nil || deviceProtocol != nil {
            let modelText = model ?? ""
            isSD = deviceProtocol == "Secure Digital"
                || modelText.localizedCaseInsensitiveContains("SDXC")
                || (modelText.localizedCaseInsensitiveContains("SD") && modelText.localizedCaseInsensitiveContains("Reader") && deviceInternal == true)
        }
        let capacity = values?.volumeTotalCapacity.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) }
        let detail = [model, deviceProtocol, capacity].compactMap { $0 }.joined(separator: " · ")
        return Description(name: name, detail: detail.isEmpty ? nil : detail, isInternalDisk: isInternalDisk, isBuiltInSDReader: isSD)
    }
}
