import AVFoundation
import Foundation

/// Lists cameras by name. Enumeration does not require or trigger camera permission.
public enum CameraProbe {
    public static func cameraNames() -> [String] {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera]
        if #available(macOS 14.0, *) {
            types.append(.external)
            types.append(.continuityCamera)
        } else {
            types.append(.externalUnknown)
        }
        let session = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .unspecified)
        var names: [String] = []
        for device in session.devices where !names.contains(device.localizedName) {
            names.append(device.localizedName)
        }
        return names
    }
}
