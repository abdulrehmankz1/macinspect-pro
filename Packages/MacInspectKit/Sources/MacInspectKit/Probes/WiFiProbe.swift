import CoreWLAN
import Foundation

/// Live Wi-Fi radio facts via CoreWLAN. SSID/BSSID are never read (privacy; would need Location access).
public enum WiFiProbe {
    public static func read() -> WiFiInfo? {
        guard let interface = CWWiFiClient.shared().interface() else { return nil }
        var info = WiFiInfo(hardwarePresent: true, interfaceName: interface.interfaceName)
        let poweredOn = interface.powerOn()
        info.isPoweredOn = poweredOn
        guard poweredOn else {
            info.isAssociated = false
            return info
        }

        let rssi = interface.rssiValue()
        let rate = interface.transmitRate()
        let associated = rssi != 0 && rate > 0
        info.isAssociated = associated
        guard associated else { return info }

        let noise = interface.noiseMeasurement()
        info.rssi = rssi
        info.noise = noise == 0 ? nil : noise
        info.transmitRateMbps = rate
        info.phyMode = phyModeName(interface.activePHYMode().rawValue)
        info.band = interface.wlanChannel().flatMap { bandName($0.channelBand.rawValue) }
        return info
    }

    /// Raw values avoid referencing enum cases newer than the deployment target.
    static func phyModeName(_ rawValue: Int) -> String? {
        switch rawValue {
        case 1: return "802.11a"
        case 2: return "802.11b"
        case 3: return "802.11g"
        case 4: return "802.11n"
        case 5: return "802.11ac"
        case 6: return "802.11ax"
        case 7: return "802.11be"
        default: return nil
        }
    }

    static func bandName(_ rawValue: Int) -> String? {
        switch rawValue {
        case 1: return "2.4 GHz"
        case 2: return "5 GHz"
        case 3: return "6 GHz"
        default: return nil
        }
    }
}
