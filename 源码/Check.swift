
import AppKit
extension Pet {
    // In-process AppKit smoke test, never reads or writes the user's saved preferences.
    func check() {
        func verify(_ ok:Bool, line:Int = #line) {
            if !ok { print("FAIL line",line,view.bounds.size,panelSize,view.pose); fflush(stdout); exit(1) }
        }
        verify(panel.isVisible && !panel.isOpaque && !panel.canBecomeKey)
        func select(_ tag:Int) {
            let menu = makeMenu()
            let items = menu.items + menu.items.flatMap { $0.submenu?.items ?? [] }
            let item = items.first { $0.tag == tag }!
            verify(NSApp.sendAction(item.action!,to:item.target,from:item))
        }
        for n in sizes.indices {
            select(n+20)
            verify(view.bounds.size == panelSize)
        }
        select(21)
        for styleID in styles.indices {
            select(styleID+10)
            for pose in Pose.allCases {
                view.show(pose)
                panel.display()
                let image = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                view.cacheDisplay(in:view.bounds,to:image)
                var solid = 0
                for x in 0..<20 { for y in 0..<20 {
                    if image.colorAt(x:x*image.pixelsWide/20,y:y*image.pixelsHigh/20)!.alphaComponent > 0.7 { solid += 1 }
                }}
                verify(solid > 70 && solid < 300)
                verify(image.colorAt(x:1,y:1)!.alphaComponent < 0.1)
            }
        }
        print("PASS 4 looks × 12 rendered poses, transparent corners, 3 sizes")
        for taps in 1...2 {
            for eventType in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
                let event = NSEvent.mouseEvent(with:eventType,location:NSPoint(x:88,y:80),modifierFlags:[],timestamp:0,windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:taps,pressure:1)!
                panel.sendEvent(event)
            }
            verify(view.pose == (taps == 1 ? .paw : .play))
        }
        select(3); verify(view.pose == .nap)
        select(3); verify(view.pose == .sit)
        lastTouch = Date().addingTimeInterval(-91)
        tick(); verify(view.pose == .nap)
        select(5); verify(!panel.isVisible)
        select(5); verify(panel.isVisible)
        let f = panel.screen!.visibleFrame
        let corner = bounded(NSPoint(x:f.maxX+10,y:f.minY-50),size:panelSize,frame:f)
        verify(abs(corner.x + panelSize.width - f.maxX) < 0.1 && corner.y == f.minY)
        print("PASS click, double click, sleep, wake, idle, hide, show, edge clamp")
        let now = Date()
        let center = NSPoint(x:panel.frame.midX,y:panel.frame.midY)
        track(center,now:now); verify(!sleeping)
        let left = NSPoint(x:f.minX+30,y:f.midY), right = NSPoint(x:f.maxX-30,y:f.midY)
        let begin = panel.frame.origin
        var posesSeen = Set<Pose>()
        for frame in 0...180 {
            track(left,time:100+Double(frame)/60)
            if view.pose.walking { posesSeen.insert(view.pose) }
        }
        verify(posesSeen.count == 4 && panel.frame.minX < begin.x && !panel.frame.contains(left))
        verify(trail?.moving == false && view.pose == .look && !view.lookRight)
        let stop = panel.frame
        for frame in 1...30 { track(NSPoint(x:left.x+CGFloat(frame%3),y:left.y),time:104+Double(frame)/60) }
        verify(panel.frame == stop)
        track(NSPoint(x:stop.midX,y:stop.midY),time:105)
        verify(panel.frame == stop)
        view.pressed = true; track(right,time:106); verify(panel.frame == stop); view.pressed = false
        for frame in 0...100 { track(right,time:107+Double(frame)/60) }
        verify(panel.frame.minX > stop.minX && !panel.frame.contains(right) && view.lookRight)
        for hz in [30,60,120] {
            let screen = NSRect(x:-1920,y:0,width:1920,height:1080)
            var path = Trail(NSPoint(x:300,y:100))
            var travelled:CGFloat = 0
            for i in 0..<(hz*4) {
                let old = path.position
                let goal = i < hz/2 ? NSPoint(x:-1880,y:820) : NSPoint(x:-1100,y:222)
                path.advance(pointer:goal,size:panelSize,screen:screen,time:Double(i)/Double(hz))
                let length = hypot(path.position.x-old.x,path.position.y-old.y)
                verify(length < 2200.1*(i == 0 ? 1/60 : 1/CGFloat(hz)))
                travelled += length
            }
            verify(travelled > 1150 && !path.moving && screen.contains(NSRect(origin:path.position,size:panelSize)))
        }
        print("PASS gait, approach, hover, hold, settle, reversal, cross-display 30/60/120 Hz paths")
        select(32); verify(!watch && view.pose == .sit)
        let frozen = panel.frame
        track(left); verify(panel.frame == frozen)
        select(32); select(3); track(center); verify(sleeping && view.pose == .nap)
        select(3)
        pointerTime = now.addingTimeInterval(-3)
        nextRoll = now; select(33); roll(now:now); verify(view.pose == .sit)
        select(33); roll(now:now); verify(view.pose == .belly && nextRoll > now)
        rest()
        let testRect = NSRect(x:f.minX+40,y:f.minY+45,width:350,height:150)
        let target = NSWindow(contentRect:testRect,styleMask:.borderless,backing:.buffered,defer:false)
        target.orderFrontRegardless()
        RunLoop.main.run(until:Date().addingTimeInterval(0.2))
        let original = panel.frame
        select(31)
        verify(perched && view.pose == .perch)
        let front = frontRect(pid:ProcessInfo.processInfo.processIdentifier)
        print("Window lookup",front as Any,"expected",target.frame)
        verify(front == target.frame)
        moveToEdge(target.frame)
        verify(abs(panel.frame.minY-target.frame.maxY+sizes[sizeID]*0.12)<1.1)
        target.setFrameOrigin(NSPoint(x:testRect.minX+80,y:testRect.minY+25))
        RunLoop.main.run(until:Date().addingTimeInterval(0.2))
        if let moved = frontRect(pid:ProcessInfo.processInfo.processIdentifier) {
            verify(moved == target.frame)
            moveToEdge(moved)
            verify(abs(panel.frame.maxX-moved.maxX+16)<1.1)
        } else { verify(false) }
        target.orderOut(nil)
        select(31); verify(!perched && panel.frame == original)
        print("PASS follow off, idle wake, manual nap, random roll, real window bounds, moved window, restore")
        let mon = Calendar.current.date(from:DateComponents(year:2026,month:12,day:14,hour:18,minute:0))!
        let sun = Calendar.current.date(byAdding:.day,value:-1,to:mon)!
        homeTime(sun); verify(lastFish.isEmpty)
        homeTime(mon.addingTimeInterval(-1)); verify(lastFish.isEmpty)
        homeTime(mon); verify(view.pose == .fish && !lastFish.isEmpty)
        rest(); homeTime(mon.addingTimeInterval(20)); verify(view.pose == .sit)
        select(36); homeTime(mon.addingTimeInterval(86400)); verify(view.pose == .sit)
        setHomeTime(1085); homeTime(mon.addingTimeInterval(86700)); verify(view.pose == .fish)
        rest(); select(34); verify(view.pose == .fish)
        print("PASS weekday, weekend, duplicate prevention, time change, off, manual fish")
        select(4)
        verify(view.pose == .nap && deadline!.timeIntervalSinceNow > 1498)
        select(4)
        verify(deadline == nil && view.pose == .sit && status.button?.title == "")
        focus(1.1)
        DispatchQueue.main.asyncAfter(deadline:.now()+2.6) {
            verify(self.deadline == nil && self.view.pose == .paw && self.view.message.contains("喝口水"))
            print("PASS 25-minute setting, cancel, shortened timer, wake-up reminder")
            self.rest()
            var frames = Set<Int>()
            let start = CACurrentMediaTime()
            self.readPointer = {
                let t = CACurrentMediaTime()-start
                frames.insert(Int(self.panel.frame.minX))
                return NSPoint(x:f.minX+32+min(t,1)*0.65*f.width,y:f.midY+sin(t*5)*80)
            }
            self.installTracker()
            DispatchQueue.main.asyncAfter(deadline:.now()+1) {
                print("Distinct horizontal window positions in one second:", frames.count)
                verify(frames.count >= 24)
                fflush(stdout)
                select(6)
            }
        }
    }
}
