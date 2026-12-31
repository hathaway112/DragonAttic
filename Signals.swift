import Foundation
import CoreAudio
import IOKit.ps

struct HouseReading {
    let battery: Int?
    /// Also true while a MacBook is on external power at its charge limit.
    let charging: Bool
    let night: Bool
    let music: Bool
    let player: String?
    let bpm: Double?
}

/// Read only public battery and audio-client state. No audio taps or media-library access.
final class HouseSignals {
    init() {}

    func read() -> HouseReading {
        let (level, external) = Self.power()
        let hour = Calendar.autoupdatingCurrent.component(.hour, from: Date())
        let player = Self.musicOutput()
        // An active HAL stream supplies no reliable tempo. Leave it to manual tapping.
        return HouseReading(battery: level, charging: external, night: Self.late(hour),
                            music: player != nil, player: player, bpm: nil)
    }

    static func late(_ hour: Int) -> Bool {
        hour >= 23 || hour < 6
    }

    private static func power() -> (Int?, Bool) {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else { return (nil, false) }
        for source in sources {
            guard let data = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue()
                                as? [String: Any],
                  data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  data[kIOPSIsPresentKey] as? Bool != false else { continue }
            let external = data[kIOPSIsChargingKey] as? Bool == true ||
                           data[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            guard let current = data[kIOPSCurrentCapacityKey] as? Int, current >= 0,
                  let full = data[kIOPSMaxCapacityKey] as? Int, full > 0
            else { return (nil, external) }
            let fraction = min(1, Double(current) / Double(full))
            return (Int((fraction * 100).rounded()), external)
        }
        return (nil, false)
    }

    // Recognise dedicated music apps and their audio helpers only. An app's own
    // alerts or an open but silent stream can still count as an active output.
    static func playerName(_ bundleID: String) -> String? {
        let id = bundleID.lowercased()
        switch id {
        case "com.apple.music": return "Apple Music"
        case "com.netease.163music", "com.netease.163music.helper",
             "com.netease.163music.helper.renderer", "com.netease.163music.helper.plugin":
            return "网易云音乐"
        case "com.kugou.kgyouth": return "酷狗概念版"
        case "com.kugou.kugoumusicmac", "com.kugou.kugoumac", "com.kugou.kugoumusic":
            return "酷狗音乐"
        case "com.spotify.client", "com.spotify.client.helper",
             "com.spotify.client.helper.renderer": return "Spotify"
        case "com.tencent.qqmusicmac", "com.tencent.qqmusicmac.helper",
             "com.tencent.qqmusicmac.helper.renderer", "com.tencent.qqmusic":
            return "QQ音乐"
        case "com.tidal.desktop", "com.tidal.desktop.helper": return "TIDAL"
        case "com.apple.itunes": return "iTunes"
        case "com.foobar2000.mac": return "foobar2000"
        default: return nil
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func musicOutput() -> String? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyProcessObjectList)
        var bytes: UInt32 = 0
        let stride = UInt32(MemoryLayout<AudioObjectID>.stride)
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &bytes) == noErr,
              bytes >= stride, bytes % stride == 0 else { return nil }
        var ids = [AudioObjectID](repeating: 0, count: Int(bytes / stride))
        let result = ids.withUnsafeMutableBytes { raw in
            AudioObjectGetPropertyData(system, &list, 0, nil, &bytes, raw.baseAddress!)
        }
        // Clients may disappear between calls. Skip stale IDs and retry next poll.
        guard result == noErr else { return nil }
        var output = address(kAudioProcessPropertyIsRunningOutput)
        var bundle = address(kAudioProcessPropertyBundleID)
        for id in ids.prefix(Int(bytes / stride)) {
            var active: UInt32 = 0
            var size = UInt32(MemoryLayout.size(ofValue: active))
            guard AudioObjectGetPropertyData(id, &output, 0, nil, &size, &active) == noErr,
                  active != 0 else { continue }
            var ref: Unmanaged<CFString>?
            size = UInt32(MemoryLayout.size(ofValue: ref))
            guard AudioObjectGetPropertyData(id, &bundle, 0, nil, &size, &ref) == noErr,
                  let identifier = ref?.takeRetainedValue() as String?,
                  let name = playerName(identifier) else { continue }
            return name
        }
        return nil
    }
}
