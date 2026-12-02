import CoreAudio
import CoreGraphics
import CoreMediaIO
import Foundation

protocol MeetingDetecting {
    func isInMeeting() -> Bool
}

/// How a finished timer is announced, decided as it finishes.
enum AlertContext: Equatable {
    case normal
    /// In a meeting with Alert during meetings off: the sound plays once,
    /// with no loop, no spoken name and no banner.
    case meetingQuiet
    /// In a meeting with Alert during meetings on: the full alert, and a
    /// floating alert that shows even while the screen is shared, when macOS
    /// hides its own banners.
    case meetingForced

    static func resolve(inMeeting: Bool, alertsDuringMeetings: Bool) -> AlertContext {
        guard inMeeting else { return .normal }
        return alertsDuringMeetings ? .meetingForced : .meetingQuiet
    }
}

/// macOS gives apps no way to tell that the screen is being shared, so a
/// meeting is read from what a call uses: another app taking input from a
/// microphone, a camera in use, or a mirrored display.
struct SystemMeetingDetector: MeetingDetecting {
    /// Apple processes that record for a call or a recording someone started.
    /// Every other Apple process is left out: Siri, dictation and Sound
    /// Recognition can keep a microphone open all day.
    private static let appleMeetingProcessPrefixes = [
        "com.apple.FaceTime",
        "com.apple.avconferenced",
        "com.apple.Safari",
        "com.apple.WebKit",
        "com.apple.VoiceMemos",
        "com.apple.QuickTimePlayerX",
        "com.apple.PhotoBooth"
    ]

    func isInMeeting() -> Bool {
        Self.microphoneIsInUse() || Self.cameraIsInUse() || Self.displayIsMirrored()
    }

    static func countsAsMeeting(bundleID: String?) -> Bool {
        guard let bundleID, !bundleID.isEmpty else { return false }
        guard bundleID.hasPrefix("com.apple.") else { return true }
        return appleMeetingProcessPrefixes.contains { bundleID.hasPrefix($0) }
    }

    // MARK: Microphone

    private static func microphoneIsInUse() -> Bool {
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard let processes = audioObjectIDs(of: system, kAudioHardwarePropertyProcessObjectList) else {
            // Before macOS 14.2 there are no process objects; a device that
            // only records and is running is the next best thing.
            return inputOnlyDeviceIsRunning()
        }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        return processes.contains { process in
            guard audioUInt32(of: process, kAudioProcessPropertyIsRunningInput) == 1,
                  audioUInt32(of: process, kAudioProcessPropertyPID).map(pid_t.init) != ownPID else { return false }
            return countsAsMeeting(bundleID: audioString(of: process, kAudioProcessPropertyBundleID))
        }
    }

    private static func inputOnlyDeviceIsRunning() -> Bool {
        let system = AudioObjectID(kAudioObjectSystemObject)
        let devices = audioObjectIDs(of: system, kAudioHardwarePropertyDevices) ?? []
        return devices.contains { device in
            // A device that also plays sound is running whenever anything
            // plays through it, call or not.
            streamCount(of: device, scope: kAudioObjectPropertyScopeInput) > 0
                && streamCount(of: device, scope: kAudioObjectPropertyScopeOutput) == 0
                && audioUInt32(of: device, kAudioDevicePropertyDeviceIsRunningSomewhere) == 1
        }
    }

    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func audioObjectIDs(
        of object: AudioObjectID,
        _ selector: AudioObjectPropertySelector
    ) -> [AudioObjectID]? {
        var address = address(selector)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr else { return nil }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.stride)
        guard !ids.isEmpty else { return [] }
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &ids) == noErr else { return nil }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.stride))
    }

    private static func audioUInt32(of object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var address = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func audioString(of object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func streamCount(of device: AudioObjectID, scope: AudioObjectPropertyScope) -> Int {
        var address = address(kAudioDevicePropertyStreams, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr else { return 0 }
        return Int(size) / MemoryLayout<AudioStreamID>.stride
    }

    // MARK: Camera

    private static func cameraIsInUse() -> Bool {
        var address = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return false }
        var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.stride)
        guard !devices.isEmpty else { return false }
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, size, &used, &devices) == noErr else { return false }
        return devices.prefix(Int(used) / MemoryLayout<CMIOObjectID>.stride).contains { device in
            var address = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard)
            )
            var running: UInt32 = 0
            var used: UInt32 = 0
            let size = UInt32(MemoryLayout<UInt32>.size)
            return CMIOObjectGetPropertyData(device, &address, 0, nil, size, &used, &running) == noErr && running != 0
        }
    }

    // MARK: Mirroring

    private static func displayIsMirrored() -> Bool {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success else { return false }
        return displays.prefix(Int(count)).contains { CGDisplayIsInMirrorSet($0) != 0 }
    }
}
