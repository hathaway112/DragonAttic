import AppKit

enum Shape { case tiny, tucked, peek, room }
enum Face:Int { case nap, peek, files, headset, plug, moon }
enum Gesture { case hello, stars, pat, leap, spin, grab, sleepy, charger, late, greeting }
enum Place { case parkour, chase, window, pet, lamp, radio, bed, files, title, music, shelf, pin, fold, more, undo, pick, stop, tap }
struct Spot { let rect:NSRect; let action:Place; let help:String }

final class Home {
    let defaults:UserDefaults?
    let shelf:FileShelf
    let audio=Jukebox()
    var shape=Shape.tucked
    var small=false
    var autoMusic=true
    var autoParkour=false
    var windowPhysics=true
    var cursorPranks=true
    enum Outing {case inside, departing, running, returning}
    var outing=Outing.inside
    var away:Bool {outing != .inside}
    var returning:Bool {outing == .returning}
    var reminders=true
    var pinned=false
    var sleeping=false
    var audioTab=false
    var dragging=false
    var busy=false
    var clock=0.0
    var origin=ProcessInfo.processInfo.systemUptime
    var reading=HouseReading(battery:nil,charging:false,night:false,music:false,player:nil,bpm:nil)
    var nextBed=0.0
    var nextLow=0.0
    var started:Double=0
    var until:Double = -1
    var message=""
    var activity:Gesture = .hello
    var waveID=0
    var sparksAt:Double = -30
    var bops=[Double]()
    var tappedBPM:Double?
    var tapEnd:Double = -1
    var tapOrigin:Double = 0
    var alertPending:Gesture?
    var visit=0
    var hovered:Place?
    var readyForAlerts=true

    init(prefs:UserDefaults?, store:URL?) {
        defaults=prefs
        shelf=FileShelf(store:store)
        small=prefs?.bool(forKey:"minimal") ?? false
        autoParkour=prefs?.bool(forKey:"autoParkour") ?? false
        windowPhysics=prefs?.object(forKey:"windowPhysics") as? Bool ?? true
        cursorPranks=prefs?.object(forKey:"cursorPranks") as? Bool ?? true
        autoMusic=prefs?.object(forKey:"music") as? Bool ?? true
        reminders=prefs?.object(forKey:"reminders") as? Bool ?? true
    }
    func save() {
        defaults?.set(small,forKey:"minimal")
        defaults?.set(autoParkour,forKey:"autoParkour")
        defaults?.set(windowPhysics,forKey:"windowPhysics")
        defaults?.set(cursorPranks,forKey:"cursorPranks")
        defaults?.set(autoMusic,forKey:"music")
        defaults?.set(reminders,forKey:"reminders")
    }
    var speaking:Bool {clock<until}
    var delta:Double {clock-started}
    var localMusic:Bool {audio.playing}
    var manual:Bool {tappedBPM != nil && clock<tapEnd}
    var music:Bool {localMusic || manual || (autoMusic && reading.music)}
    var low:Bool { (reading.battery ?? 100)<=20 && !reading.charging }
    var beat:Double { (clock-tapOrigin)*((manual ? tappedBPM:reading.bpm) ?? 96)/60 }
    var pulse:CGFloat {
        if localMusic { return audio.pulse }
        return music ? CGFloat(pow(max(0,cos(beat*2 * .pi)),3)):0
    }
    var face:Face {
        if dragging {return .peek}
        if speaking {
            switch activity {
            case .grab:return .files
            case .charger:return .plug
            case .late:return .moon
            case .sleepy:return .nap
            case .hello,.leap,.spin,.pat,.stars:
                if !sleeping && shape == .room && delta<1.85 {return .peek}
            default:break
            }
        }
        if sleeping {return .nap}
        if music {return .headset}
        if low && reminders {return .plug}
        if shape == .tucked && clock.truncatingRemainder(dividingBy:32)>4.8 {return .nap}
        return .peek
    }
    var fullBody:Bool { face == .peek && !dragging }
    func announce(_ action:Gesture,_ text:String,_ duration:Double=3.6) {
        activity=action; started=clock; until=clock+duration; message=text
    }
    func greeting() {
        visit+=1
        if low && reminders {nextLow=clock+1800;announce(.charger,"只剩 \(reading.battery ?? 0)% 啦，帮我接上电源？",5)}
        else if sleeping {announce(.sleepy,"唔……再眯一会儿。")}
        else if music {announce(.greeting,"这首歌，本龙也想听。")}
        else if reading.night && reminders && clock>=nextBed {nextBed=clock+3600;announce(.late,"夜深啦，今天就到这里好不好？",4)}
        else {announce(.hello,["欢迎来本龙的小阁楼！","给你留了靠窗的位置。","门没锁，一直等你呢。"][(visit-1)%3],3.8)}
    }
    func pet() {
        sleeping=false; waveID+=1
        let actions:[Gesture]=[.pat,.leap,.spin,.hello,.stars,.pat,.leap,.spin]
        let lines=["唔……龙角不能乱摸啦！","诶嘿！接住本龙！","你看，尾巴也在摇。","哼，才没有在等你。","今天的幸运星，分你一颗。","再摸一下，就一下。","这块地毯好软呀！","呆毛有自己的想法。"]
        let i=(waveID-1)%lines.count
        announce(actions[i],lines[i],3)
        sparksAt=clock
    }
    func stars() {
        sparksAt=clock
        let s=["快看窗外！许个愿吧。","那颗星星，送给今天的你。","海的另一边也有人在看月亮。"]
        announce(.stars,s.randomElement()!,3.8)
    }
    func lamp() {
        sleeping.toggle()
        if sleeping {announce(.sleepy,"把小灯调暗啦，晚安。",3)}
        else {announce(.hello,"醒啦！你回来得刚好。",3)}
    }
    func process(_ now:HouseReading) {
        reading=now
        // A trip or file drag can delay a reminder until conditions have changed.
        if !low {
            nextLow=0
            if alertPending == .charger {alertPending=nil}
            if activity == .charger {until = -1}
        }
        if !now.night {
            nextBed=0
            if alertPending == .late {alertPending=nil}
            if activity == .late {until = -1}
        }
        if !reminders || sleeping {alertPending=nil}
        guard readyForAlerts, reminders, !dragging, !sleeping, !busy, !speaking else {return}
        if low && clock>=nextLow {
            alertPending = .charger;nextLow=clock+1800
        } else if !low && now.night && clock>=nextBed && clock>10 {
            alertPending = .late; nextBed=clock+3600
        }
    }
    func tap() {
        if let previous=bops.last, clock-previous>1.65 || clock-previous<0.2 {bops=[]}
        bops.append(clock)
        bops=Array(bops.suffix(6))
        sleeping=false;tapOrigin=clock
        guard bops.count>1 else {announce(.greeting,"跟着拍子再点几下。",1.4);return}
        let value=60*Double(bops.count-1)/max(0.001,clock-bops[0])
        tappedBPM=min(220,max(40,value.rounded()))
        tapEnd=clock+300
        announce(.greeting,"跟上啦！\(Int(tappedBPM!)) BPM",1.8)
    }
    var musicName:String {
        if localMusic {return audio.file?.deletingPathExtension().lastPathComponent ?? "正在播放"}
        if manual {return "手动节拍 · \(Int(tappedBPM ?? 96)) BPM"}
        if reading.music && autoMusic {return (reading.player ?? "音乐播放器")+" · 轻轻摇摆"}
        return "选首本地音乐，一起摇摆"
    }
    func clearMusic() {
        audio.stop()
        tapEnd = -1;tappedBPM=nil;bops=[]
    }
    func receive(_ files:[URL]) {
        dragging=false;audioTab=false;sleeping=false
        let count=shelf.add(files)
        announce(.grab, count>0 ? "接住啦！替你收好 \(count) 件。":"已经在暂存架上啦。",3.9)
        sparksAt=clock
    }
    var compactLines:(String,String) {
        if dragging {return ("伸手接住！","松开暂存 · 原件留在原处")}
        let n=shelf.count
        if speaking && (activity == .late || activity == .charger || activity == .grab) {
            if activity == .late {return ("该睡觉啦","夜深啦，休息一下吧")}
            if activity == .charger {return ("电量只剩 \(reading.battery ?? 0)%","本龙抱着电源线来救场啦")}
            return ("本龙收好啦","已暂存 \(n) 件 · 点击查看")}
        if sleeping {return ("嘘，本龙在睡觉","点我进屋 · 开灯叫醒我")}
        if music {return ("一起听歌",musicName)}
        if low && reminders {return ("该充电啦","电量 \(reading.battery ?? 0)% · 接上电源吧")}
        if n>0 {return ("白龙小屋","暂存了 \(n) 件 · 点我进屋")}
        return ("白龙小屋","点我进屋 · 拖入文件暂存")
    }
}
