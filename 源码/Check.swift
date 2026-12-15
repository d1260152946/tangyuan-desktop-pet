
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
        rest()
        let startFrame = panel.frame
        verify(companion && !watch && autoWalk)
        let preview = NSImage(size:NSSize(width:5*132,height:4*146))
        for n in styles.indices {
            select(10+n)
            let eye = view.eyeCenter
            verify(view.distanceFromCat(eye) < 1 && view.distanceFromCat(.init(x:-90,y:eye.y)) > 80)
            func target(_ dx:CGFloat, _ dy:CGFloat) -> CGPoint {
                CGPoint(x:panel.frame.minX+eye.x+dx,y:panel.frame.minY+eye.y+dy)
            }
            for i in 0..<8 {
                let a = CGFloat(i)*CGFloat.pi/4
                let pointer = target(cos(a)*67,sin(a)*67)
                for k in 0...48 { track(pointer,time:10+Double(i)+Double(k)/60) }
                let state = view.attention
                verify(state.nearby && state.eyes.x*cos(a)+state.eyes.y*sin(a)>0.6)
                verify(abs(state.tilt) <= 13.01 && panel.frame == startFrame)
            }
            for (column,d) in [CGPoint.zero,CGPoint(x:-65,y:30),CGPoint(x:55,y:-38),CGPoint(x:0,y:74),CGPoint(x:0,y:0)].enumerated() {
                view.attention = Attention()
                for k in 0...(column == 4 ? 136 : 60) {
                    track(target(d.x,d.y),time:20+Double(k)/60)
                }
                if column == 4 { verify(view.attention.blink > 0.96) }
                if CommandLine.arguments.contains("--preview") {
                    let bmp = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                    view.cacheDisplay(in:view.bounds,to:bmp)
                    preview.lockFocus()
                    bmp.draw(in:NSRect(x:column*132,y:(3-n)*146,width:132,height:145))
                    preview.unlockFocus()
                }
            }
            for k in 0...75 { track(target(0,-340),time:24+Double(k)/60) }
            verify(!view.attention.nearby && view.attention.tilt == 0 && view.attention.blink == 0)
        }
        if CommandLine.arguments.contains("--preview") {
            let png = NSBitmapImageRep(data:preview.tiffRepresentation!)!.representation(using:.png,properties:[:])!
            try! png.write(to:URL(fileURLWithPath:".build/preview.png"))
        }
        var gaze = Attention()
        _ = gaze.update(point:.init(x:100,y:0),center:.zero,gap:81,time:0,reduced:false)
        verify(!gaze.nearby)
        _ = gaze.update(point:.init(x:100,y:0),center:.zero,gap:80,time:0.016,reduced:false)
        verify(gaze.nearby && gaze.eyes.x > gaze.head.x)
        print("PASS static panel, 4 rigs × 8 directions, blink and return, 80 pt threshold, eye lead")
        var handPoint = CGPoint(x:startFrame.midX,y:startFrame.midY)
        readPointer = { handPoint }
        for kind in [NSEvent.EventType.leftMouseDown,.leftMouseDragged,.leftMouseUp] {
            if kind == .leftMouseDragged { handPoint.x -= 50; handPoint.y += 22 }
            let event = NSEvent.mouseEvent(with:kind,location:NSPoint(x:88,y:80),modifierFlags:[],timestamp:0,windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
            panel.sendEvent(event)
        }
        verify(panel.frame.origin == startFrame.offsetBy(dx:-50,dy:22).origin && !view.pressed && !view.dragged)
        panel.setFrameOrigin(startFrame.origin)
        readPointer = { NSEvent.mouseLocation }
        holdUntil = 0
        print("PASS AppKit mouse-down, drag, release")
        for taps in 1...2 {
            for eventType in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
                let event = NSEvent.mouseEvent(with:eventType,location:NSPoint(x:88,y:80),modifierFlags:[],timestamp:0,windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:taps,pressure:1)!
                panel.sendEvent(event)
            }
            verify(view.pose == (taps == 1 ? .paw : .play))
        }
        checkTouchGestures(verify)
        select(3); verify(view.pose == .nap)
        select(40); verify(view.pose == .sit)
        lastTouch = Date().addingTimeInterval(-91)
        tick(); verify(view.pose == .nap)
        select(5); verify(!panel.isVisible)
        select(5); verify(panel.isVisible)
        let f = panel.screen!.visibleFrame
        let corner = bounded(NSPoint(x:f.maxX+10,y:f.minY-50),size:panelSize,frame:f)
        verify(abs(corner.x + panelSize.width - f.maxX) < 0.1 && corner.y == f.minY)
        print("PASS click, double click, sleep, wake, idle, hide, show, edge clamp")
        let contextItems = makeMenu().items.filter { !$0.isSeparatorItem }
        verify(contextItems.map(\.title) == [
            "汤圆桌宠  ·  " + styles[style], "击个掌", "玩毛线球", "翻个肚皮",
            "行为模式 · 原地陪伴", "自主散步", "现在走一圈", "随机翻肚皮", "叫醒汤圆",
            "陪我专注 25 分钟", "下班叼鱼 · 18:00", "换个模样", "调整大小", "暂时隐藏", "退出汤圆桌宠"
        ])
        if let pawMenu = status.menu {
            menuNeedsUpdate(pawMenu)
            verify(pawMenu.items.map(\.title) == makeMenu().items.map(\.title))
            verify(pawMenu.item(withTag:44) == nil && makeMenu().item(withTag:44) == nil)
        } else { verify(false) }
        print("PASS original menu order and no manual peek entry in either menu")
        // A window on the MacBook screen is eligible even when the pet lives above it.
        let builtIn = NSRect(x:0,y:63,width:1512,height:886)
        let external = NSRect(x:-509,y:982,width:2560,height:1440)
        let foregroundWindow = NSRect(x:168,y:64,width:1019,height:820)
        verify(PeekLayout(window:foregroundWindow,screen:external,panel:panelSize,side:104) == nil)
        verify(YarnLayout(window:foregroundWindow,screen:external,side:104) == nil)
        let sceneScreen = edgeSceneScreen(for:foregroundWindow,visibleFrames:[external,builtIn])
        verify(sceneScreen == builtIn)
        if let sceneScreen {
            verify(PeekLayout(window:foregroundWindow,screen:sceneScreen,panel:panelSize,side:104) != nil)
            verify(YarnLayout(window:foregroundWindow,screen:sceneScreen,side:104) != nil)
        }
        verify(edgeSceneScreen(for:NSRect(x:100,y:870,width:500,height:300),visibleFrames:[builtIn,external]) == external)
        verify(edgeSceneScreen(for:NSRect(x:3000,y:0,width:500,height:300),visibleFrames:[builtIn,external]) == nil)
        print("PASS both automatic window-edge scenes select the foreground window display")
        let peekScreen = NSRect(x:0,y:0,width:1100,height:850)
        let peekRect = NSRect(x:100,y:100,width:650,height:430)
        guard let layout = PeekLayout(window:peekRect,screen:peekScreen,panel:panelSize,side:sizes[sizeID]) else {
            print("FAIL expected peeking space"); exit(1)
        }
        verify(layout.frame.contains(layout.anchor) && layout.edgeY == peekRect.maxY)
        verify(PeekLayout(window:peekScreen,screen:peekScreen,panel:panelSize,side:sizes[sizeID]) == nil)
        var bit = PeekGame(layout:layout,started:1000)
        func step(_ at:Double,_ distance:CGFloat) { bit.advance(distance:distance,time:at) }
        let far:CGFloat = 160, near:CGFloat = 20
        step(1000.2,far); verify(bit.pose == .ears)
        step(1000.7,far); verify(bit.pose == .face)
        step(1000.8,near); verify(bit.pose == .ears && bit.caught == 1)
        step(1001,near); verify(bit.caught == 1)
        step(1001.2,80); verify(bit.pose == .ears)
        step(1001.9,far); step(1002.4,far); verify(bit.pose == .face)
        step(1002.5,near); verify(bit.caught == 2 && bit.pose == .ears)
        step(1003.5,far); step(1004,far); verify(bit.pose == .face)
        step(1004.1,near); verify(bit.caught == 3 && bit.pose == .belly)
        step(1006.2,near); verify(bit.pose == .finished)
        var ignored = PeekGame(layout:layout,started:0)
        ignored.advance(distance:far,time:16); verify(ignored.pose == .finished)
        print("PASS window-edge peek, hysteresis, three catches, belly and timeout")
        let originalPeekFrame = panel.frame
        let screen = panel.screen!.visibleFrame
        let mockWindow = NSRect(x:screen.minX+20,y:screen.minY+30,width:420,height:210)
        let mockLayout = PeekLayout(window:mockWindow,screen:screen,panel:panelSize,side:sizes[sizeID])!
        let distantPointer = CGPoint(x:mockLayout.anchor.x-180,y:mockLayout.anchor.y)
        func peekFrame() -> NSBitmapImageRep {
            panel.display()
            let image = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:image)
            return image
        }
        func silhouette(_ image:NSBitmapImageRep) -> [Bool] {
            var mask = [Bool]()
            for x in stride(from:0,to:image.pixelsWide,by:3) {
                for y in stride(from:0,to:image.pixelsHigh,by:3) {
                    mask.append(image.colorAt(x:x,y:y)!.alphaComponent > 0.5)
                }
            }
            return mask
        }
        func ink(_ image:NSBitmapImageRep) -> Int { silhouette(image).filter { $0 }.count }
        verify(sleeping && !beginPeek(window:mockWindow,screen:screen,owner:0,pointer:distantPointer,time:499))
        select(40)
        select(41)
        verify(!beginPeek(window:mockWindow,screen:screen,owner:0,pointer:distantPointer,time:499))
        select(41)
        verify(!beginPeek(window:mockWindow,screen:screen,owner:0,pointer:mockLayout.anchor,time:499))
        print("PASS automatic peek skips sleep, disabled stroll, nearby pointer and no window headroom")
        for styleID in styles.indices {
            select(styleID+10)
            verify(beginPeek(window:mockWindow,screen:screen,owner:0,pointer:distantPointer,time:500))
            verify(panel.ignoresMouseEvents && !panel.canBecomeKey && panel.frame != originalPeekFrame)
            let little = ink(peekFrame())
            let spot = peek!.game.layout.anchor, away = CGPoint(x:spot.x-180,y:spot.y)
            track(away,time:500.1); track(away,time:500.6)
            verify(peek?.game.pose == .face && little > 0 && ink(peekFrame()) > little)
            track(spot,time:501); track(away,time:501.1); track(away,time:501.6)
            track(spot,time:502); track(away,time:502.1); track(away,time:502.6)
            track(spot,time:503); verify(peek?.game.pose == .belly)
            let motionTimes = [503.07,503.31,503.53,503.84,504.2]
            let flips = motionTimes.map { time in
                track(spot,time:time)
                verify(peek?.game.pose == .belly)
                return peekFrame()
            }
            verify(ink(flips.last!) > little)
            if !view.reduced {
                let shapes = flips.map(silhouette)
                let deltas = zip(shapes,shapes.dropFirst()).map { pair in
                    zip(pair.0,pair.1).filter { $0.0 != $0.1 }.count
                }
                verify(deltas.filter { $0 >= 16 }.count >= 3)
            }
            track(spot,time:505); verify(peek == nil && panel.frame == originalPeekFrame && !panel.ignoresMouseEvents)
        }
        verify(beginPeek(window:mockWindow,screen:screen,owner:0,pointer:distantPointer,time:510))
        select(5); verify(peek == nil && panel.frame == originalPeekFrame && !panel.isVisible && !panel.ignoresMouseEvents)
        select(5)
        print("PASS AppKit peek animates four styles, clicks pass through, restores origin and hide cancels")
        let toyScreen = NSRect(x:0,y:0,width:1000,height:760)
        let toyWindow = NSRect(x:160,y:120,width:620,height:330)
        guard let toy = YarnLayout(window:toyWindow,screen:toyScreen,side:152) else { verify(false); return }
        verify(toyScreen.contains(toy.frame) && YarnLayout(window:toyScreen,screen:toyScreen,side:152) == nil)
        var solo = YarnGame(layout:toy,started:0)
        var played = YarnGame(layout:toy,started:0)
        let blank = CGPoint(x:-500,y:-500)
        for i in 1...210 {
            let t = Double(i)/100
            solo.advance(pointer:blank,time:t)
            played.advance(pointer:blank,time:t)
        }
        verify(solo.phase == .rolling && solo.ball.y == toy.floor && solo.ball.x != toy.shelf.x)
        let toyTarget = played.ball
        played.advance(pointer:CGPoint(x:toyTarget.x+toy.direction*30,y:toyTarget.y),time:2.11)
        played.advance(pointer:CGPoint(x:toyTarget.x-toy.direction*10,y:toyTarget.y),time:2.12)
        for i in 213...400 { played.advance(pointer:blank,time:Double(i)/100) }
        verify(played.returns == 1 && played.phase != .retrieve)
        for i in 211...639 { solo.advance(pointer:blank,time:Double(i)/100) }
        verify(solo.phase == .retrieve && solo.cat.y < toy.lip)
        for i in 640...800 { solo.advance(pointer:blank,time:Double(i)/100) }
        verify(solo.phase == .finished)
        print("PASS yarn ball falls, pointer sends it back, idle cat jumps down and picks it up")
        let toyHome = panel.frame
        let toyMock = NSRect(x:screen.minX+80,y:screen.minY+75,width:470,height:220)
        let realBlank = CGPoint(x:screen.minX-400,y:screen.minY-400)
        select(10)
        verify(beginYarn(window:toyMock,screen:screen,owner:0,pointer:realBlank,time:700))
        verify(panel.ignoresMouseEvents && !panel.canBecomeKey && panel.frame != toyHome)
        var yarnFrames = [NSBitmapImageRep]()
        let capture = CommandLine.arguments.contains("--yarn-frames")
        for i in 1...780 {
            track(realBlank,time:700+Double(i)/100)
            if [39,92,143,211,648,691].contains(i) {
                let rendered = peekFrame()
                verify(ink(rendered) > 120)
                if capture { yarnFrames.append(rendered) }
            }
        }
        verify(yarn == nil && panel.frame == toyHome && !panel.ignoresMouseEvents)
        if let first = yarnFrames.first {
            let w = first.size.width, h = first.size.height
            let strip = NSImage(size:NSSize(width:w*3,height:h*2))
            strip.lockFocus()
            for (i,frame) in yarnFrames.enumerated() { frame.draw(in:NSRect(x:CGFloat(i%3)*w,y:CGFloat(1-i/3)*h,width:w,height:h)) }
            strip.unlockFocus()
            if let tiff = strip.tiffRepresentation, let png = NSBitmapImageRep(data:tiff)?.representation(using:.png,properties:[:]) {
                try! png.write(to:URL(fileURLWithPath:".build/yarn-frames.png"))
            }
        }
        verify(beginYarn(window:toyMock,screen:screen,owner:0,pointer:realBlank,time:800))
        select(5); verify(yarn == nil && panel.frame == toyHome && !panel.isVisible && !panel.ignoresMouseEvents)
        select(5)
        select(13)
        print("PASS AppKit yarn stage renders without taking clicks and clears on hide or completion")
        let now = Date()
        let center = NSPoint(x:panel.frame.midX,y:panel.frame.midY)
        track(center,now:now); verify(!sleeping)
        let left = NSPoint(x:f.minX+30,y:f.midY), right = NSPoint(x:f.maxX-30,y:f.midY)
        let begin = panel.frame.origin
        select(41)
        nextStroll = 50
        track(left,time:51)
        verify(stroll == nil && !autoWalk)
        select(41)
        nextStroll = 51
        track(left,time:52)
        verify(stroll != nil)
        let duration = stroll!.duration
        track(left,time:52+duration)
        verify(abs(panel.frame.minX-begin.x) > 70 && f.contains(panel.frame))
        track(left,time:52+duration*2+0.1)
        verify(panel.frame.origin == begin && stroll == nil && view.pose == .sit)
        select(42); nextStroll = 60
        track(center,time:61); verify(stroll == nil)
        track(left,time:62); track(left,time:63)
        verify(stroll != nil)
        let paused = panel.frame
        let hand = CGPoint(x:paused.midX,y:paused.midY)
        track(hand,time:63.1); track(hand,time:64)
        verify(panel.frame == paused && stroll == nil && view.pose == .sit)
        lastTouch = Date().addingTimeInterval(-100)
        tick(); verify(sleeping && idleNap)
        nextStroll = 65
        track(left,time:66); verify(!sleeping && stroll != nil)
        select(42); verify(stroll == nil && !requestedStroll)
        select(3); nextStroll = 68; track(left,time:69)
        verify(sleeping && !idleNap && stroll == nil)
        select(40)
        print("PASS stroll opt-out, out and back, stop for pointer, manual walk")
        select(32)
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
        select(40); verify(!watch && view.pose == .sit)
        let frozen = panel.frame
        track(left); verify(panel.frame == frozen)
        select(3); track(center); verify(sleeping && view.pose == .nap)
        select(40)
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
            select(32)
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

    private func checkTouchGestures(_ report:(Bool,Int)->Void) {
        func verify(_ ok:Bool, line:Int = #line) { report(ok,line) }
        let original = panel.frame, oldPointer = readPointer, oldHold = holdUntil
        let oldStyle = style, oldSize = sizeID
        var pointer = NSPoint.zero
        readPointer = { pointer }
        defer {
            view.cancelTouch()
            readPointer = oldPointer
            style = oldStyle
            sizeID = oldSize
            panel.setFrame(original,display:true)
            holdUntil = oldHold
            rest()
        }
        func send(_ type:NSEvent.EventType,_ p:NSPoint,count:Int = 1) {
            pointer = panel.convertPoint(toScreen:p)
            let event = NSEvent.mouseEvent(with:type,location:p,modifierFlags:[],
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,
                context:nil,eventNumber:1,clickCount:count,pressure:1)!
            panel.sendEvent(event)
        }
        // Compare just the relevant patch, not a moving head or a speech bubble above the tail.
        func sample(_ patch:NSRect,elapsed:TimeInterval) -> [CGFloat] {
            view.reactionStart = CACurrentMediaTime()-elapsed
            view.needsDisplay = true
            let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:bitmap)
            let sx = CGFloat(bitmap.pixelsWide)/view.bounds.width
            let sy = CGFloat(bitmap.pixelsHigh)/view.bounds.height
            var values = [CGFloat]()
            for y in stride(from:Int(patch.minY),to:Int(patch.maxY),by:2) {
                for x in stride(from:Int(patch.minX),to:Int(patch.maxX),by:2) {
                    let color = bitmap.colorAt(x:Int(CGFloat(x)*sx),y:bitmap.pixelsHigh-1-Int(CGFloat(y)*sy))!
                    values.append(color.alphaComponent*(1+color.redComponent))
                }
            }
            return values
        }
        func changed(_ patch:NSRect,_ t1:Double,_ t2:Double) -> Bool {
            let a = sample(patch,elapsed:t1), b = sample(patch,elapsed:t2)
            return zip(a,b).filter { abs($0.0-$0.1) > 0.05 }.count >= 6
        }

        rest()
        for n in styles.indices {
            style = n
            for size in sizes.indices {
                chooseSize(size)
                let r = view.sitterRect
                let tail = NSPoint(x:r.minX+0.12*r.width,y:r.minY+0.21*r.height)
                verify(view.touchZone(at:view.eyeCenter) == .head && view.touchZone(at:tail) == .tail)
                verify(view.touchZone(at:NSPoint(x:r.minX+0.65*r.width,y:r.minY+0.11*r.height)) == .body)
            }
            chooseSize(n % sizes.count)
            let r = view.sitterRect, home = panel.frame
            let head = NSPoint(x:view.eyeCenter.x,y:view.eyeCenter.y+0.08*r.height)
            let tail = NSPoint(x:r.minX+0.12*r.width,y:r.minY+0.21*r.height)
            send(.leftMouseDown,head)
            if n == 0 { RunLoop.main.run(until:Date().addingTimeInterval(0.58)) }
            else { view.beginPetting() }
            verify(view.pressed && !view.dragged && view.reaction == .petting)
            if !view.reduced {
                verify(changed(NSRect(x:r.minX,y:r.midY,width:r.width,height:r.height/2),0.30,0.75))
            }
            send(.leftMouseUp,head)
            verify(view.reaction == nil && !view.pressed && view.pose == .sit && panel.frame == home)
            send(.leftMouseDown,tail); send(.leftMouseUp,tail)
            verify(view.reaction == .flick && view.pose == .sit && panel.frame == home)
            if !view.reduced {
                verify(changed(NSRect(x:r.minX,y:r.minY,width:0.30*r.width,height:0.33*r.height),0.125,0.29))
            }
            send(.leftMouseDown,tail,count:2); send(.leftMouseUp,tail,count:2)
            verify(view.reaction == nil && view.pose == .play)
            rest()
            send(.leftMouseDown,head); send(.leftMouseUp,head)
            verify(view.reaction == nil && view.pose == .paw)
            rest()
            send(.leftMouseDown,head)
            send(.leftMouseDragged,NSPoint(x:head.x-15,y:head.y+8))
            verify(view.dragged && view.reaction == nil)
            send(.leftMouseUp,head)
            verify(panel.frame.origin == home.offsetBy(dx:-15,dy:8).origin && view.pose == .sit)
            panel.setFrame(home,display:true)
            holdUntil = 0
        }
        print("PASS AppKit head hold, tail flick, scoped motion, tap, double-click and drag arbitration")
    }
}
