import Foundation
let s = HouseSignals()
for h in 0..<24 {
    precondition(HouseSignals.late(h) == ([23,0,1,2,3,4,5].contains(h)))
}
for name in ["com.apple.Music", "com.netease.163music", "com.netease.163music.helper.renderer", "com.kugou.kgyouth", "com.spotify.client", "com.tencent.QQMusicMac"] {
    precondition(HouseSignals.playerName(name) != nil)
}
for nonMusic in ["com.google.Chrome", "com.apple.Safari", "com.apple.systemsound", "com.netease.163music.helper.alerts", "com.apple.Music.fake", "com.openai.codex"] {
    precondition(HouseSignals.playerName(nonMusic) == nil)
}
print("clock + bundle checks passed")
let before=ProcessInfo.processInfo.systemUptime
print("live",s.read())
let start=ProcessInfo.processInfo.systemUptime
print("first", Int((start-before)*1000),"ms")
for _ in 0..<30 {
    let r = s.read()
    precondition(r.music == (r.player != nil))
    precondition(r.bpm == nil)
}
print("warm mean", (ProcessInfo.processInfo.systemUptime-start)*1000/30,"ms")
