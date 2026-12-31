#if INTEGRATION
import AppKit

extension Companion {
    func checkRunningRoutes(_ verify:(Bool,String)->Void) {
        let dock=Anchor(middle:480,edge:568,width:179,band:32,scale:2)
        let course=WindowCourse(visible:CGRect(x:0,y:32,width:960,height:535),anchor:dock)
        let windows=[PlayWindow(id:1,box:CGRect(x:28,y:104,width:307,height:197)),
                     PlayWindow(id:2,box:CGRect(x:350,y:58,width:264,height:166)),
                     PlayWindow(id:3,box:CGRect(x:639,y:142,width:288,height:209))]
        let occluder=PlayWindow(id:4,box:CGRect(x:0,y:97,width:340,height:311))
        let maximized=PlayWindow(id:5,box:CGRect(x:0,y:32,width:960,height:536))
        verify(!course.rails([occluder]+windows).contains(where:{$0.id==1}),"occluded windows cannot support the dragon")
        let split=course.rails([PlayWindow(id:7,box:CGRect(x:395,y:112,width:152,height:260)),
                                PlayWindow(id:8,box:CGRect(x:8,y:84,width:924,height:180))])
        verify(split.filter{$0.id==8 && $0.edge == .top}.count==2,"partial overlap splits window ledges")
        verify(PlayWindow.appKitRect(CGRect(x:-900,y:-350,width:320,height:200),primaryTop:956)==CGRect(x:-900,y:1106,width:320,height:200),"global display coordinate conversion")
        for (index,layouts) in [windows,[maximized],[],[occluder]+windows].enumerated() {
            let trip=RooftopTrip(course:course,windows:layouts,seed:index)
            var last=trip.pose.foot
            var samples=0
            for _ in 0...1700 {
                trip.tick(1/60)
                let pos=trip.pose.foot
                guard course.field.insetBy(dx:-0.5,dy:-0.5).contains(pos),hypot(pos.x-last.x,pos.y-last.y)<50 else {
                    verify(false,"discontinuous or offscreen pose \(pos) in fixture \(index)");return
                }
                if trip.phase == .sprint,let rail=trip.rail {
                    guard rail.gap(pos)<0.01 else {verify(false,"runner left ledge");return}
                    samples+=1
                }
                last=pos
                if trip.done {break}
            }
            verify(trip.done && trip.pose.foot==course.gate && samples>50,"route \(index) completed with grounded strides")
            switch index {
            case 0:verify(Set(trip.visited.prefix(3).map(\.id))==[1,2,3],"consecutive jumps visit three different windows")
            case 1:verify(trip.visited.contains(where:{$0.wall}),"ceiling-height windows allow wall runs")
            case 2:verify(trip.visited.allSatisfy{$0.edge == .floor},"empty desktop uses visible floor")
            default:break
            }
        }
        let moving=RooftopTrip(course:course,windows:windows)
        while moving.phase != .sprint && !moving.done {moving.tick(1/60)}
        guard let id=moving.rail?.id,let index=windows.firstIndex(where:{$0.id==id}) else {verify(false,"first landing");return}
        var changed=windows
        let base=moving.rail!.base
        changed[index].box.origin.y+=30
        moving.refresh(changed)
        for _ in 0..<16 {moving.tick(1/60)}
        verify(abs(moving.pose.foot.y-base-30)<0.35,"moving window carries the runner")
        changed.remove(at:index)
        let last=moving.pose.foot
        moving.refresh(changed)
        verify(moving.pose.foot==last && moving.rail?.id != id && moving.replans==1,"closing support redirects without teleporting")
        for time:Double in [0.05,0.76,1.77,3,4.5,7.3,11,16] {
            let trip=RooftopTrip(course:course,windows:windows,seed:2)
            for _ in 0..<Int(time*60) {trip.tick(1/60)}
            let point=trip.pose.foot
            trip.recall();trip.tick(0)
            guard hypot(point.x-trip.pose.foot.x,point.y-trip.pose.foot.y)<0.01 else {verify(false,"recall jumped at \(time)");return}
            for _ in 0..<190 {trip.tick(1/60)}
            guard trip.done else {verify(false,"recall timeout");return}
        }
        verify(true,"eight early and late recalls return seamlessly")
    }
}
#endif
