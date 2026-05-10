import Foundation
import CoreAudio

struct AudioInputDevice: Equatable {
    let id: AudioDeviceID
    let uid: String
    let name: String
    let isDefault: Bool
}

final class AudioInputDeviceManager {
    private let selectedUIDKey = "selectedAudioInputDeviceUID"
    private let selectedNameKey = "selectedAudioInputDeviceName"

    var selectedUID: String? {
        UserDefaults.standard.string(forKey: selectedUIDKey)
    }

    var selectedName: String? {
        UserDefaults.standard.string(forKey: selectedNameKey)
    }

    func selectSystemDefault() {
        UserDefaults.standard.removeObject(forKey: selectedUIDKey)
        UserDefaults.standard.removeObject(forKey: selectedNameKey)
    }

    func selectDevice(_ device: AudioInputDevice) {
        UserDefaults.standard.set(device.uid, forKey: selectedUIDKey)
        UserDefaults.standard.set(device.name, forKey: selectedNameKey)
    }

    func inputDevices() -> [AudioInputDevice] {
        let defaultID = defaultInputDeviceID()
        return allDeviceIDs()
            .filter { hasInputStreams(deviceID: $0) }
            .filter { isAlive(deviceID: $0) }
            .filter { !isHidden(deviceID: $0) }
            .filter { canBeDefaultInput(deviceID: $0) }
            .compactMap { deviceID in
                guard let uid = stringProperty(
                    deviceID: deviceID,
                    selector: kAudioDevicePropertyDeviceUID
                ) else { return nil }

                let name = stringProperty(
                    deviceID: deviceID,
                    selector: kAudioObjectPropertyName
                ) ?? uid

                guard !isSystemWrapper(name: name, uid: uid) else {
                    return nil
                }

                return AudioInputDevice(
                    id: deviceID,
                    uid: uid,
                    name: name,
                    isDefault: deviceID == defaultID
                )
            }
            .sorted { lhs, rhs in
                if lhs.isDefault != rhs.isDefault { return lhs.isDefault }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    func selectedDevice() -> AudioInputDevice? {
        guard let selectedUID else { return nil }
        return inputDevices().first { $0.uid == selectedUID }
    }

    func effectiveInputDeviceID() -> AudioDeviceID? {
        if let selected = selectedDevice() {
            return selected.id
        }
        return defaultInputDeviceID()
    }

    private func allDeviceIDs() -> [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size
        ) == noErr else { return [] }

        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var devices = Array(repeating: AudioDeviceID(), count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &devices
        ) == noErr else { return [] }

        return devices
    }

    private func defaultInputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var deviceID = AudioDeviceID()
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        ) == noErr else { return nil }

        return deviceID == kAudioObjectUnknown ? nil : deviceID
    }

    private func hasInputStreams(deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )

        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr else {
            return false
        }
        return size > 0
    }

    private func isAlive(deviceID: AudioDeviceID) -> Bool {
        uint32Property(
            deviceID: deviceID,
            selector: kAudioDevicePropertyDeviceIsAlive
        ) == 1
    }

    private func isHidden(deviceID: AudioDeviceID) -> Bool {
        uint32Property(
            deviceID: deviceID,
            selector: kAudioDevicePropertyIsHidden
        ) == 1
    }

    private func canBeDefaultInput(deviceID: AudioDeviceID) -> Bool {
        uint32Property(
            deviceID: deviceID,
            selector: kAudioDevicePropertyDeviceCanBeDefaultDevice,
            scope: kAudioObjectPropertyScopeInput
        ) == 1
    }

    private func isSystemWrapper(name: String, uid: String) -> Bool {
        let lowerName = name.lowercased()
        let lowerUID = uid.lowercased()
        return lowerName.contains("cadefaultdeviceaggregate")
            || lowerUID.contains("cadefaultdeviceaggregate")
            || lowerName == "default"
            || lowerUID == "default"
    }

    private func stringProperty(deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, pointer)
        }

        guard status == noErr else {
            return nil
        }

        return value?.takeRetainedValue() as String?
    }

    private func uint32Property(
        deviceID: AudioDeviceID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> UInt32? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )

        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr else {
            return nil
        }

        return value
    }
}
