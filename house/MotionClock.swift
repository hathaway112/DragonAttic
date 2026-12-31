import AppKit

/// All visible motion shares a display clock. Leave the display link paused
/// while the house rests. In particular, don't run a 60 Hz loop for a slit.
enum MotionClock {
    static func frameTime(_ target:Double, observed:Double, origin:Double, previous:Double)->Double {
        // CADisplayLink and systemUptime use the monotonic, sleep-paused clock.
        // A late callback still belongs to its scheduled presentation time.
        let sane=target.isFinite && abs(target-observed)<0.10
        return max(previous,(sane ? target:observed)-origin)
    }

    static func rate(home h:Home, transition:Bool, travelling:Bool, maximum:Double, saving:Bool)->Double {
        let active=saving ? 30:min(120,maximum)
        if transition || travelling {return active}
        if h.shape == .tiny && !h.dragging {return 12}
        if h.dragging || (h.music && !h.sleeping) || (h.speaking && h.activity == .grab) {return min(60,active)}
        if h.shape == .room {
            if h.speaking || h.clock-h.sparksAt<2.7 {return min(60,active)}
            return saving ? 15:30
        }
        if h.shape == .peek {return saving ? 15:30}
        return saving ? 10:15
    }
}
