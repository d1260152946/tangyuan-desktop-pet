import AppKit

final class Pet: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var panel:NSPanel!
    let view = PetView()
    var status:NSStatusItem!
    var style = 0, sizeID = 1
    var deadline:Date?
    var sleeping = false, hidden = false, idleNap = false
    var perched = false, watch = false, autoRoll = true
    var stroll:Stroll?
    var peek:PeekVisit?
    var yarn:YarnVisit?
    var nextYarn = CACurrentMediaTime() + Double.random(in:50...75)
    var nextPeek = CACurrentMediaTime() + Double.random(in:32...55)
    var autoWalk = true, requestedStroll = false
    var nextStroll = CACurrentMediaTime() + Double.random(in:40...72)
    var freeOrigin:NSPoint?
    var lastPointer = NSPoint.zero, pointerTime = Date.distantPast
    var nextRoll = Date().addingTimeInterval(.random(in:24...62))
    var homeMinute = 1080, lastFish = ""
    var tracking:Timer?, windowTimer:Timer?
    var displayDriver:AnyObject?
    var readPointer:() -> NSPoint = { NSEvent.mouseLocation }
    var trail:Trail?
    var holdUntil:TimeInterval = 0
    var automaticBelly = false
    var lastTouch = Date()
    var timeout:Timer?, clock:Timer?
    var panelSize:NSSize { NSSize(width:max(176,ceil(sizes[sizeID]*1.14)),height:sizes[sizeID]+44) }
    func applicationDidFinishLaunching(_ notification:Notification) {
        if !checking {
            style = max(0,min(styles.count-1,prefs.integer(forKey:"look")))
            sizeID = max(0,min(sizes.count-1,prefs.object(forKey:"size") as? Int ?? 1))
            autoWalk = prefs.object(forKey:"autoWalk") as? Bool ?? true
            autoRoll = prefs.object(forKey:"roll") as? Bool ?? true
            homeMinute = prefs.object(forKey:"homeMinute") as? Int ?? 1080
            lastFish = prefs.string(forKey:"fishDay") ?? ""
        }
        view.pet = self
        panel = NSPanel(contentRect:NSRect(origin:.zero,size:panelSize),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces,.ignoresCycle,.fullScreenAuxiliary]
        panel.contentView = view
        view.toolTip = "长按头摸摸 · 点尾巴甩尾 · 单击击掌 · 双击扑球 · 拖动搬家 · 右键菜单"
        let f = NSScreen.main!.visibleFrame
        var origin = NSPoint(x:f.maxX-panelSize.width-26,y:f.minY+16)
        if !checking, let pos = prefs.string(forKey:"origin") {
            let saved = NSPointFromString(pos)
            let center = NSPoint(x:saved.x+panelSize.width/2,y:saved.y+panelSize.height/2)
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                origin = bounded(saved,size:panelSize,frame:screen.visibleFrame)
            }
        }
        panel.setFrameOrigin(origin)
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:"汤圆桌宠")
        status.button?.imagePosition = .imageLeading
        status.button?.toolTip = "汤圆桌宠 · 菜单"
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        panel.orderFrontRegardless()
        view.show(.sit)
        clock = Timer.scheduledTimer(withTimeInterval:1,repeats:true) { [weak self] _ in self?.tick() }
        if !checking {
            installTracker()
        }
        if checking { DispatchQueue.main.async { self.check() } }
    }
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        endPeek()
        endYarn()
        guard let window = panel, let screen = window.screen ?? NSScreen.main else { return }
        stopWalking()
        window.setFrameOrigin(bounded(window.frame.origin,size:panelSize,frame:screen.visibleFrame))
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        setHidden(false)
        return true
    }
    func remember() {
        guard !checking else { return }
        prefs.set(NSStringFromPoint(freeOrigin ?? peek?.home.origin ?? yarn?.home.origin ?? panel.frame.origin),forKey:"origin")
        prefs.set(style,forKey:"look")
        prefs.set(sizeID,forKey:"size")
    }
    func say(_ pose:Pose,_ text:String = "",seconds:Double) {
        endPeek()
        endYarn()
        timeout?.invalidate()
        stopWalking()
        automaticBelly = false
        view.show(pose,text)
        timeout = Timer.scheduledTimer(withTimeInterval:seconds,repeats:false) { [weak self] _ in self?.rest() }
    }
    func rest() {
        endPeek()
        endYarn()
        timeout?.invalidate()
        timeout = nil
        automaticBelly = false
        stopWalking()
        view.show(sleeping || deadline != nil ? .nap : (perched ? .perch : .sit))
    }
    func touch(double:Bool) {
        lastTouch = Date()
        sleeping = false
        nextRoll = lastTouch.addingTimeInterval(.random(in:24...62))
        say(double ? .play : .paw,seconds:double ? 2.2 : 1.55)
    }
    func focus(_ seconds:TimeInterval) {
        deadline = Date().addingTimeInterval(seconds)
        sleeping = false
        tick()
        say(.nap,"我陪你专心一会儿",seconds:3)
    }
    func tick() {
        if let end = deadline {
            let remaining = Int(ceil(end.timeIntervalSinceNow))
            if remaining <= 0 {
                deadline = nil
                status.button?.title = ""
                lastTouch = Date()
                say(.paw,"伸个懒腰，喝口水吧",seconds:12)
            } else {
                status.button?.title = String(format:" %02d:%02d",remaining/60,remaining%60)
            }
        } else if !hidden && !perched && !sleeping && !view.pressed && peek == nil && yarn == nil && timeout == nil && stroll == nil && !requestedStroll && Date().timeIntervalSince(lastTouch) > 90 {
            sleeping = true
            idleNap = true
            scheduleStroll()
            rest()
        }
        if !checking { homeTime(Date()); roll(now:Date()) }
    }
    func setHidden(_ value:Bool) {
        if value { view.cancelTouch(); view.pressed = false; view.dragged = false }
        endPeek()
        endYarn()
        stopWalking()
        hidden = value
        if value { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }
    func chooseSize(_ id:Int) {
        let frame = panel.frame, screen = panel.screen ?? NSScreen.main!
        stopWalking()
        sizeID = id
        let o = NSPoint(x:frame.midX-panelSize.width/2,y:frame.minY)
        panel.setFrame(NSRect(origin:bounded(o,size:panelSize,frame:screen.visibleFrame),size:panelSize),display:true)
        remember()
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        populate(menu)
    }
    func makeMenu()->NSMenu {
        let m = NSMenu()
        populate(m)
        return m
    }
    private func populate(_ m:NSMenu) {
        func item(_ label:String,_ tag:Int, in menu:NSMenu, checked:Bool = false) {
            let i = menu.addItem(withTitle:label,action:#selector(act(_:)),keyEquivalent:"")
            i.target = self
            i.tag = tag
            i.state = checked ? .on : .off
        }
        func list(_ title:String,_ labels:[String],_ index:Int,_ base:Int) {
            let submenu = NSMenu(title:title)
            for (i,label) in labels.enumerated() { item(label,base+i,in:submenu,checked:i==index) }
            m.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu = submenu
        }
        m.addItem(withTitle:"汤圆桌宠  ·  " + styles[style],action:nil,keyEquivalent:"")
        item("击个掌",1,in:m)
        item("玩毛线球",2,in:m)
        item("翻个肚皮",30,in:m)
        m.addItem(.separator())
        let modes = NSMenu()
        item("原地陪伴",40,in:modes,checked:companion)
        item("跟随鼠标",32,in:modes,checked:watch && !perched && (!sleeping || idleNap))
        item("趴在前台窗口",31,in:modes,checked:perched)
        item("安静睡觉",3,in:modes,checked:sleeping && !idleNap)
        let current = modes.items.first { $0.state == .on }?.title ?? "原地陪伴"
        m.addItem(withTitle:"行为模式 · " + current,action:nil,keyEquivalent:"").submenu = modes
        item("自主散步",41,in:m,checked:autoWalk)
        item(stroll != nil || requestedStroll ? "停止散步" : "现在走一圈",42,in:m)
        item("随机翻肚皮",33,in:m,checked:autoRoll)
        if sleeping && deadline == nil { item("叫醒汤圆",43,in:m) }
        m.addItem(.separator())
        item(deadline == nil ? "陪我专注 25 分钟" : "结束本次专注",4,in:m)
        let time = homeMinute < 0 ? "已关闭" : String(format:"%02d:%02d",homeMinute/60,homeMinute%60)
        let fish = NSMenu()
        item("现在叼条鱼",34,in:fish)
        item("设置周一至周五的时间…",35,in:fish)
        item("关闭提醒",36,in:fish,checked:homeMinute < 0)
        m.addItem(withTitle:"下班叼鱼 · " + time,action:nil,keyEquivalent:"").submenu = fish
        m.addItem(.separator())
        list("换个模样",styles,style,10)
        list("调整大小",["小巧","标准","大号"],sizeID,20)
        item(hidden ? "显示汤圆桌宠" : "暂时隐藏",5,in:m)
        m.addItem(.separator())
        item("退出汤圆桌宠",6,in:m)
    }
    @objc func act(_ sender:NSMenuItem) {
        let tag = sender.tag
        if tag == 6 { NSApp.terminate(nil); return }
        if tag == 5 { setHidden(!hidden); return }
        endPeek()
        endYarn()
        lastTouch = Date()
        if hidden { setHidden(false) }
        switch tag {
        case 30: say(.belly,seconds:4)
        case 3,31,32,40,42,43:
            let cancel = tag == 42 && (stroll != nil || requestedStroll)
            let wasPerched = perched
            if perched { togglePerch() }
            scheduleStroll()
            watch = tag == 32
            sleeping = tag == 3
            idleNap = false
            rest()
            if tag == 31 && !wasPerched { togglePerch() }
            if tag == 42 && !cancel {
                requestedStroll = true
                nextStroll = CACurrentMediaTime()+0.35
            }
            if watch { lastPointer = NSPoint(x:-100000,y:-100000) }
            else if !perched { remember() }
        case 41:
            autoWalk.toggle()
            if !checking { prefs.set(autoWalk,forKey:"autoWalk") }
            if stroll != nil { stopWalking() }
            scheduleStroll()
        case 33:
            autoRoll.toggle()
            if !checking { prefs.set(autoRoll,forKey:"roll") }
        case 34: deliverFish()
        case 35: editTime()
        case 36: setHomeTime(-1)
        case 1,2: touch(double:tag == 2)
        case 4:
            if deadline == nil { focus(25*60) }
            else { deadline = nil; status.button?.title = ""; rest() }
        case 10..<(10+styles.count): style = tag-10; remember(); view.needsDisplay = true
        case 20..<(20+sizes.count): chooseSize(tag-20)
        default: break
        }
    }
}

let app = NSApplication.shared
let delegate = Pet()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
