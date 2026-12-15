import AppKit
import QuartzCore

// Keep subpixel position independent of AppKit's pixel-rounded window origin.
struct Trail {
    var position:CGPoint
    var velocity = CGVector.zero
    var leftOfPointer:Bool?
    var moving = false
    var facingRight = true
    var phase:CGFloat = 0
    var lastTime:TimeInterval?
    var distance:CGFloat = 0
    init(_ origin:CGPoint) { position = origin }

    // Analytic critically damped spring. A long main-thread stall must not
    // teleport the panel or advance the animation by several frames at once.
    mutating func advance(pointer p:CGPoint, size:NSSize, screen:NSRect, time:TimeInterval) {
        let dt = min(0.05,max(0.001,time-(lastTime ?? time-1/60)))
        lastTime = time
        let center = position.x+size.width/2
        let gap:CGFloat = 30
        var left = leftOfPointer ?? (center <= p.x)
        if p.x < screen.minX+size.width+gap { left = false }
        else if p.x > screen.maxX-size.width-gap { left = true }
        else if p.x-center > 56 { left = true }
        else if p.x-center < -56 { left = false }
        leftOfPointer = left
        let dest = bounded(NSPoint(x:left ? p.x-size.width-gap : p.x+gap,
                                   y:p.y-size.height/2-6),size:size,frame:screen)
        let dx = position.x-dest.x, dy = position.y-dest.y
        let separation = hypot(dx,dy)
        if !moving && separation < 14 { return }
        if separation < 0.8 && hypot(velocity.dx,velocity.dy) < 20 {
            position = dest
            velocity = .zero
            moving = false
            distance = 0
            facingRight = left
            return
        }
        moving = true
        let omega:CGFloat = 18
        let decay = exp(-omega*dt)
        func integrate(_ diff:CGFloat,_ speed:CGFloat) -> (CGFloat,CGFloat) {
            let k = speed + omega*diff
            return ((diff+k*dt)*decay-diff, (speed-omega*k*dt)*decay)
        }
        let (mx,vx) = integrate(dx,velocity.dx)
        let (my,vy) = integrate(dy,velocity.dy)
        let step = hypot(mx,my)
        let limit = min(1,2200*dt/max(0.001,step))
        velocity = CGVector(dx:vx*limit,dy:vy*limit)
        position.x += mx*limit
        position.y += my*limit
        if abs(velocity.dx) > 45 { facingRight = velocity.dx > 0 }
        distance += step*limit
        phase = (phase + min(3.8*dt,step*limit/(size.width*0.66))).truncatingRemainder(dividingBy:1)
    }
}

extension Pet {
    func installTracker() {
        lastPointer = NSEvent.mouseLocation
        if #available(macOS 14.0, *) {
            let link = view.displayLink(target:self,selector:#selector(frameTick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum:30,maximum:120,preferred:120)
            link.isPaused = true
            link.add(to:.main,forMode:.default)
            displayDriver = link
        }
        tracking = Timer.scheduledTimer(withTimeInterval:displayDriver == nil ? 1/60 : 1/30,repeats:true) { [weak self] _ in
            guard let self = self, !self.hidden, !self.perched else { return }
            if #available(macOS 14.0, *), let link = self.displayDriver as? CADisplayLink, !link.isPaused { return }
            self.track(self.readPointer())
        }
        windowTimer = Timer.scheduledTimer(withTimeInterval:0.2,repeats:true) { [weak self] _ in
            if self?.perched == true { self?.follow() }
            else { self?.validatePeekTarget(); self?.validateYarnTarget() }
        }
    }
    @objc func frameTick() { track(readPointer()) }
    func driver(_ running:Bool) {
        if #available(macOS 14.0, *), let link = displayDriver as? CADisplayLink, link.isPaused == running {
            link.isPaused = !running
        }
    }
    func stopWalking() {
        driver(false)
        trail = nil
        stroll = nil
        if view.attention.nearby || view.attention.animating {
            view.attention = Attention()
            view.needsDisplay = true
        }
        if view.pose.walking || view.pose == .look { view.show(.sit) }
    }
    func track(_ p:NSPoint, time:TimeInterval = CACurrentMediaTime(), now:Date = Date()) {
        if yarn != nil { advanceYarn(p,time:time); return }
        if peek != nil { advancePeek(p,time:time); return }
        if view.reaction != nil { return }
        let changed = p != lastPointer
        guard !hidden, !perched, deadline == nil, !view.dragged, !view.pressed,
              time >= holdUntil, !sleeping || idleNap else { stopWalking(); return }
        if !watch {
            accompany(p,time:time,now:now)
            if !view.attention.nearby {
                tryYarn(p,time:time)
                if yarn == nil { tryPeek(p,time:time) }
            }
            return
        }
        if sleeping && idleNap && changed {
            sleeping = false
            idleNap = false
            nextRoll = now.addingTimeInterval(.random(in:24...62))
            rest()
        }
        if changed && view.pose == .belly && automaticBelly { rest() }
        guard timeout == nil, !sleeping else { stopWalking(); return }
        if changed { lastPointer = p; pointerTime = now; lastTouch = now }
        if !changed && trail?.moving != true {
            if view.pose == .look && now.timeIntervalSince(pointerTime) > 1.4 { view.show(.sit) }
            driver(false)
            return
        }
        // A person moving onto the stationary cat must be able to catch it.
        if trail?.moving != true && panel.frame.insetBy(dx:-4,dy:-4).contains(p) {
            stopWalking()
            return
        }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(p) }) ?? panel.screen else { return }
        var step = trail ?? Trail(panel.frame.origin)
        step.advance(pointer:p,size:panelSize,screen:screen.visibleFrame,time:time)
        trail = step
        driver(step.moving)
        let origin = NSPoint(x:step.position.x.rounded(),y:step.position.y.rounded())
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        let right = step.moving ? step.facingRight : p.x > panel.frame.midX
        let pose:Pose = step.moving && step.distance > 4 ? Pose.steps[view.reduced ? 0 : Int(step.phase*4)] : .look
        if view.pose != pose || view.lookRight != right {
            view.lookRight = right
            view.show(pose)
        }
    }
}
