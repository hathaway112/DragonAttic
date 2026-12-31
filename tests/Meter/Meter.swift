import Foundation

@main
enum Tests {
    static func main() {
        for fps in [15,24,30,60,120] {
            var meter=HouseMeter()
            let delta = 1 / Double(fps)
            for _ in 0..<2*fps { meter.sample(average:-160,peak:-6,elapsed:delta) }
            precondition(meter.value==0)
            var maxima=[CGFloat](), minima=[CGFloat]()
            for _ in 0..<8 {
                var top:CGFloat = 0, low:CGFloat = 1
                for i in 0..<fps/2 {
                    let attack = Double(i)/Double(fps) < 0.065
                    meter.sample(average:attack ? -9 : -28, peak:attack ? -2 : -20,elapsed:delta)
                    precondition((0...1).contains(meter.value))
                    top=max(top,meter.value); low=min(low,meter.value)
                }
                maxima.append(top); minima.append(low)
            }
            print("fps",fps,"weakest pulse",maxima.min()!,"highest valley",minima.max()!)
            precondition(maxima.min()! > 0.64 && minima.max()! < 0.26)
            for _ in 0..<2*fps { meter.sample(average:-160,peak:0,elapsed:delta) }
            precondition(meter.value==0)
            meter.sample(average:.nan,peak:.infinity,elapsed:.nan)
            precondition(meter.value==0)
        }
        let jukebox=Jukebox()
        let local=URL(fileURLWithPath:"build/silent.wav")
        // Only the file/volume filter is under test. Do not play or record audio.
        do { try Data().write(to:local,options:.withoutOverwriting) }
        catch { precondition(FileManager.default.fileExists(atPath:local.path)) }
        precondition(Jukebox.accepts(local))
        for file in [URL(string:"https://example.org/test.mp3")!,
                     URL(string:"file://remote.host/export/song.wav")!,
                     URL(fileURLWithPath:"Jukebox.swift"),
                     URL(fileURLWithPath:"build/missing.wav")] {
            precondition(!Jukebox.accepts(file))
        }
        jukebox.tick()
        precondition(jukebox.file == nil && !jukebox.playing && jukebox.progress==0 && jukebox.pulse==0)
        jukebox.stop()
        print("file checks passed; play never called")
    }
}
