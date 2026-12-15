import AppKit

// Quartz uses a top-left origin on the primary display. Only consider visible,
// normal-layer windows of the foreground process. No screenshots or title matching.
func frontRect(pid:pid_t) -> NSRect? {
    guard let top = NSScreen.screens.first?.frame.maxY,
          let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] else { return nil }
    for w in windows {
        guard w[kCGWindowOwnerPID as String] as? Int == Int(pid),
              w[kCGWindowLayer as String] as? Int == 0,
              let data = w[kCGWindowBounds as String] as? [String:Any],
              let b = CGRect(dictionaryRepresentation:data as CFDictionary),
              b.width >= 200, b.height >= 120 else { continue }
        return NSRect(x:b.minX,y:top-b.maxY,width:b.width,height:b.height)
    }
    return nil
}

// Use the display with the largest visible portion of the foreground window,
// not the display the pet will return to after the scene.
func edgeSceneScreen(for window:NSRect,visibleFrames:[NSRect]) -> NSRect? {
    var best:NSRect?
    var largest:CGFloat = 0
    for frame in visibleFrames {
        let overlap = window.intersection(frame)
        let area = overlap.isNull ? 0 : overlap.width * overlap.height
        if area > largest {
            best = frame
            largest = area
        }
    }
    return best
}

func foregroundEdgeTarget() -> (window:NSRect,screen:NSRect,owner:pid_t)? {
    guard let owner = NSWorkspace.shared.frontmostApplication?.processIdentifier,
          owner != ProcessInfo.processInfo.processIdentifier,
          let window = frontRect(pid:owner),
          let screen = edgeSceneScreen(for:window,visibleFrames:NSScreen.screens.map(\.visibleFrame)) else { return nil }
    return (window,screen,owner)
}

func dueDay(_ now:Date, minutes:Int, last:String, calendar:Calendar = .current) -> String? {
    let parts = calendar.dateComponents([.year,.month,.day,.weekday,.hour,.minute], from:now)
    let day = "\(parts.year!)-\(parts.month!)-\(parts.day!)"
    guard minutes >= 0, (2...6).contains(parts.weekday!), day != last,
          parts.hour!*60 + parts.minute! == minutes else { return nil }
    return day
}

extension Pet {
    func moveToEdge(_ rect:NSRect) {
        let available = NSScreen.screens.map(\.visibleFrame)
        let area:(NSRect)->CGFloat = { let r = rect.intersection($0); return r.isNull ? 0 : r.width*r.height }
        guard let screen = available.max(by:{area($0)<area($1)}),area(screen)>0 else { return }
        let visible = rect.intersection(screen)
        let drop:CGFloat = [0.16,0.20,0.14,0.12][style]
        let origin = NSPoint(x:visible.maxX-panelSize.width-16,y:visible.maxY-sizes[sizeID]*drop)
        let target = bounded(origin,size:panelSize,frame:screen)
        if hypot(panel.frame.minX-target.x,panel.frame.minY-target.y) > 0.9 {
            panel.setFrameOrigin(target)
        }
    }
    func follow() {
        guard perched, !hidden, !view.dragged,
              let foreground = NSWorkspace.shared.frontmostApplication,
              foreground.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let rect = frontRect(pid:foreground.processIdentifier) else { return }
        moveToEdge(rect)
    }
    func togglePerch() {
        stopWalking()
        perched.toggle()
        if perched {
            freeOrigin = panel.frame.origin
            sleeping = false
            follow()
        } else if let old = freeOrigin {
            let screen = NSScreen.screens.first { $0.frame.contains(old) } ?? NSScreen.main!
            panel.setFrameOrigin(bounded(old,size:panelSize,frame:screen.visibleFrame))
            freeOrigin = nil
        }
        rest()
    }
    func roll(now:Date) {
        guard autoRoll, peek == nil, yarn == nil, !perched, !hidden, !sleeping, deadline == nil, timeout == nil,
              !view.dragged, !view.pressed, trail?.moving != true, stroll == nil, !requestedStroll, !view.attention.nearby,
              now.timeIntervalSince(pointerTime) > 1.5, now >= nextRoll else { return }
        nextRoll = now.addingTimeInterval(.random(in:75...135))
        say(.belly,seconds:4)
        automaticBelly = true
    }
    func homeTime(_ now:Date) {
        guard !hidden, !view.dragged, let day = dueDay(now,minutes:homeMinute,last:lastFish) else { return }
        lastFish = day
        if !checking { prefs.set(day,forKey:"fishDay") }
        deliverFish()
    }
    func deliverFish() {
        sleeping = false
        lastTouch = Date()
        say(.fish,"小鱼到啦，下班回家！",seconds:15)
    }
    func setHomeTime(_ t:Int) {
        homeMinute = t
        if !checking { prefs.set(t,forKey:"homeMinute") }
    }
    func editTime() {
        let alert = NSAlert()
        alert.messageText = "几点叼鱼来接你？"
        alert.informativeText = "周一到周五按本机时间提醒。请让汤圆桌宠保持运行并可见。"
        let picker = NSDatePicker(frame:NSRect(x:0,y:0,width:164,height:28))
        picker.datePickerElements = .hourMinute
        picker.datePickerStyle = .textFieldAndStepper
        let t = homeMinute < 0 ? 1080 : homeMinute
        picker.dateValue = Calendar.current.date(bySettingHour:t/60,minute:t%60,second:0,of:Date()) ?? Date()
        alert.accessoryView = picker
        alert.addButton(withTitle:"保存")
        alert.addButton(withTitle:"取消")
        NSApp.activate(ignoringOtherApps:true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let parts = Calendar.current.dateComponents([.hour,.minute],from:picker.dateValue)
        setHomeTime(parts.hour!*60+parts.minute!)
    }
}
