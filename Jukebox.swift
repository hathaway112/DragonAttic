import AVFoundation
import Foundation

/// Per-frame visual envelope. The two inputs are the player's own levels in dBFS.
struct HouseMeter {
    private var floorDB: Double = -60
    private var lastDB: Double = -60
    private var transient: Double = 0
    private var body: Double = 0
    private var refractory: Double = 0
    private(set) var value: CGFloat = 0

    mutating func sample(average: Double, peak: Double, elapsed: Double) {
        let dt = elapsed.isFinite ? min(1, max(0.001, elapsed)) : 1.0 / 30
        let rms = average.isFinite ? max(-70, min(0, average)) : -70
        // Some decoders hold the peak longer than the average. Don't bounce on silence.
        let crest = peak.isFinite ? max(0, min(18, peak - rms)) : 0
        let db = rms + 0.24 * crest
        let energy = max(0, min(1, (db + 56) / 50))
        let loudness = energy * energy
        body += (loudness - body) * (1 - exp(-dt / (loudness > body ? 0.038 : 0.125)))

        transient *= exp(-dt / 0.112)
        refractory -= dt
        let rise = db - lastDB
        let accent = db - floorDB
        if rms > -52, rise > 0.8, accent > 1.45, refractory <= 0 {
            let attack = min(1, (rise - 0.8) / 6.4 + (accent - 1.45) / 12)
            transient = max(transient, attack * min(1, energy * 1.8))
            refractory = 0.085
        }
        floorDB += (db - floorDB) * (1 - exp(-dt / (db > floorDB ? 0.14 : 0.34)))
        lastDB = db
        let target = min(1, 0.38 * body + 0.88 * transient)
        let blend = 1 - exp(-dt / (target > value ? 0.012 : 0.055))
        value = max(0, min(1, value + (target - value) * blend))
        if value < 0.001 { value = 0 }
    }
}

/// Main-thread player. Only play(_:) can start output. No audio input or system taps.
final class Jukebox {
    private var audio: AVAudioPlayer?
    private var meter = HouseMeter()
    private var lastSample: TimeInterval = 0
    private(set) var file: URL?
    var playing: Bool { audio?.isPlaying == true }
    var pulse: CGFloat { playing ? meter.value : 0 }
    var progress: Double {
        guard let audio else { return file == nil ? 0 : 1 }
        guard audio.isPlaying else { return 1 }
        return min(1, max(0, audio.currentTime / audio.duration))
    }

    init() {}

    private static let extensions: Set<String> = [
        "mp3", "m4a", "aac", "alac", "flac", "wav", "wave", "aif", "aiff", "aifc", "caf"
    ]

    private static func localAudio(_ file: URL) -> URL? {
        guard file.isFileURL, ["", "localhost"].contains(file.host?.lowercased() ?? ""),
              file.path.hasPrefix("/"), !file.path.utf8.contains(0),
              extensions.contains(file.pathExtension.lowercased()) else { return nil }
        let local = file.standardizedFileURL.resolvingSymlinksInPath()
        guard extensions.contains(local.pathExtension.lowercased()),
              let info = try? local.resourceValues(forKeys: [
                  .isRegularFileKey, .isReadableKey, .volumeIsLocalKey,
                  .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey
              ]),
              info.isRegularFile == true, info.isReadable == true, info.volumeIsLocal == true,
              info.isUbiquitousItem != true || info.ubiquitousItemDownloadingStatus == .current
        else { return nil }
        return local
    }

    /// Eligibility for the shelf menu. AVAudioPlayer checks actual codec support on playback.
    static func accepts(_ file: URL) -> Bool { localAudio(file) != nil }

    @discardableResult
    func play(_ file: URL) -> Bool {
        guard let url = Self.localAudio(file),
              let next = try? AVAudioPlayer(contentsOf: url),
              next.duration.isFinite, next.duration > 0, next.numberOfChannels > 0
        else { return false }
        next.isMeteringEnabled = true
        guard next.prepareToPlay() else { return false }
        stop()
        guard next.play() else { return false }
        audio = next
        self.file = file
        lastSample = ProcessInfo.processInfo.systemUptime
        return true
    }

    func stop() {
        audio?.stop()
        audio = nil
        file = nil
        meter = HouseMeter()
    }

    func tick() {
        guard let audio else { return }
        guard audio.isPlaying else {
            self.audio = nil
            meter = HouseMeter()
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - lastSample
        lastSample = now
        audio.updateMeters()
        var average: Float = -160
        var peak: Float = -160
        for channel in 0..<audio.numberOfChannels {
            average = max(average, audio.averagePower(forChannel: channel))
            peak = max(peak, audio.peakPower(forChannel: channel))
        }
        meter.sample(average: Double(average), peak: Double(peak), elapsed: elapsed)
    }
}
