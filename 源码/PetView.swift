import AppKit

enum Pose: String, CaseIterable { case sit, paw, nap, play, look, perch, belly, fish, step0, step1, step2, step3
    static let steps:[Pose] = [.step0,.step1,.step2,.step3]
    var walking:Bool { Pose.steps.contains(self) }
}
let styles = ["手绘", "羊毛毡", "像素", "糯米团"]
let sizes: [CGFloat] = [104,152,212]
let checking = CommandLine.arguments.contains("--check")
let prefs = UserDefaults.standard

func bounded(_ origin:NSPoint,size:NSSize,frame:NSRect) -> NSPoint {
    NSPoint(x:max(frame.minX,min(origin.x,frame.maxX-size.width)),
            y:max(frame.minY,min(origin.y,frame.maxY-size.height)))
}

final class PetView: NSView {
    weak var pet: Pet!
    var attention = Attention()
    var spans = [Int:[(CGFloat,CGFloat,CGFloat)]]()
    let heads = styles.indices.map { NSImage(contentsOf:Bundle.main.url(forResource:"\($0)-head",withExtension:"png")!)! }
    let art = styles.indices.map { n in
        Dictionary(uniqueKeysWithValues:Pose.allCases.map { pose in
            let url = Bundle.main.url(forResource:"\(n)-\(pose.rawValue)",withExtension:"png")!
            return (pose,NSImage(contentsOf:url)!)
        })
    }
    var pose: Pose = .sit
    var message = ""
    var start = Date()
    var anchor = NSPoint.zero, home = NSPoint.zero
    var pressed = false, dragged = false, lookRight = false
    var motion: Timer?
    var pressZone = TouchZone.body
    var holdTimer:Timer?, reactionTimer:Timer?
    var reaction:TouchReaction?
    var reactionStart:TimeInterval = 0
    var rub:CGFloat = 0
    var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func mouseDown(with event:NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with:event); return }
        cancelTouch()
        pressZone = event.clickCount == 1 ? touchZone(at:convert(event.locationInWindow,from:nil)) : .body
        pressed = true
        pet.scheduleStroll()
        pet.stopWalking()
        anchor = pet.readPointer()
        home = window!.frame.origin
        dragged = false
        if pressZone == .head {
            holdTimer = Timer.scheduledTimer(withTimeInterval:0.42,repeats:false) { [weak self] _ in self?.beginPetting() }
        }
    }
    override func mouseDragged(with event:NSEvent) {
        guard pressed else { return }
        let now = pet.readPointer()
        let dx = now.x-anchor.x, dy = now.y-anchor.y
        let distance = hypot(dx,dy)
        if reaction == .petting && distance <= sizes[pet.sizeID]*0.30 {
            rub = max(-1,min(1,dx/(sizes[pet.sizeID]*0.13)))
            needsDisplay = true
            return
        }
        guard dragged || distance > 3 else { return }
        if !dragged { cancelTouch() }
        if pet.perched { pet.perched = false; pet.freeOrigin = nil; pet.rest() }
        dragged = true
        let screen = NSScreen.screens.first { $0.frame.contains(now) } ?? window?.screen ?? NSScreen.main!
        let o = NSPoint(x:home.x+dx,y:home.y+dy)
        window?.setFrameOrigin(bounded(o,size:bounds.size,frame:screen.visibleFrame))
    }
    override func mouseUp(with event:NSEvent) {
        guard pressed else { return }
        pressed = false
        pet.scheduleStroll()
        let stroked = reaction == .petting
        let poked = pressZone == .tail && pose == .sit && event.clickCount == 1
        cancelTouch()
        if dragged {
            dragged = false
            pet.holdUntil = CACurrentMediaTime()+2
            pet.remember()
        } else if stroked {
            pet.lastTouch = Date()
        } else if poked {
            startReaction(.flick)
        } else { pet.touch(double:event.clickCount >= 2) }
    }
    override func rightMouseDown(with event:NSEvent) {
        cancelTouch()
        pet.scheduleStroll()
        pet.stopWalking()
        pet.makeMenu().popUp(positioning:nil,at:convert(event.locationInWindow,from:nil),in:self)
    }
    func show(_ next:Pose,_ text:String = "") {
        if reaction != nil || holdTimer != nil { cancelTouch() }
        motion?.invalidate()
        pose = next
        message = text
        start = Date()
        needsDisplay = true
        if !reduced && (next == .paw || next == .play) {
            motion = Timer.scheduledTimer(withTimeInterval:1/30,repeats:true) { [weak self] timer in
                guard let self = self else { timer.invalidate(); return }
                self.needsDisplay = true
                if Date().timeIntervalSince(self.start) > 1.65 { timer.invalidate() }
            }
        }
    }
    func bubble(_ text:String, at y:CGFloat) {
        let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:12,weight:.semibold),
            .foregroundColor:NSColor(srgbRed:0.30,green:0.18,blue:0.15,alpha:1)]
        let s = text as NSString, dim = s.size(withAttributes:attrs)
        let r = NSRect(x:bounds.midX-dim.width/2-11,y:y,width:dim.width+22,height:26)
        let pill = NSBezierPath(roundedRect:r,xRadius:13,yRadius:13)
        NSColor(srgbRed:1,green:0.97,blue:0.91,alpha:0.98).setFill()
        pill.fill()
        NSColor(srgbRed:0.47,green:0.29,blue:0.23,alpha:0.4).setStroke()
        pill.stroke()
        s.draw(at:NSPoint(x:r.minX+11,y:r.midY-dim.height/2),withAttributes:attrs)
    }
    func ball(_ p:CGPoint,_ r:CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        let circle = NSBezierPath(ovalIn:CGRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r))
        NSColor(srgbRed:0.98,green:0.45,blue:0.48,alpha:1).setFill()
        circle.fill()
        NSColor(srgbRed:0.58,green:0.24,blue:0.28,alpha:1).setStroke()
        circle.lineWidth = 1.5
        circle.stroke()
        circle.addClip()
        NSColor(srgbRed:1,green:0.79,blue:0.69,alpha:1).setStroke()
        for delta in [-0.5,0.0,0.5] {
            let k = delta*r
            let yarn = NSBezierPath()
            yarn.move(to:CGPoint(x:p.x-r,y:p.y+k-r*0.5))
            yarn.curve(to:CGPoint(x:p.x+r,y:p.y+k+r*0.5),
                       controlPoint1:CGPoint(x:p.x-r*0.2,y:p.y+k-r*0.55),
                       controlPoint2:CGPoint(x:p.x+r*0.35,y:p.y+k))
            yarn.lineWidth = r*0.15
            yarn.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
    override func draw(_ dirtyRect:NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using:.copy)
        if let game = pet.yarn?.game { drawYarn(game); return }
        if let game = pet.peek?.game { drawPeek(game); return }
        let side = sizes[pet.sizeID]
        let image = art[pet.style][pose]!
        let strideWidth = pose.walking ? Pose.steps.map { art[pet.style][$0]!.size.width }.max()! : 0
        let scale = side / max(strideWidth,image.size.width,image.size.height)
        let w = image.size.width*scale, h = image.size.height*scale
        let t:CGFloat = reduced ? 1.65 : min(1.65,max(0,Date().timeIntervalSince(start)))
        let leap = pose == .paw ? 0.062*side*sin(.pi*min(1,t/0.34)) : 0
        let direction:CGFloat = pet.style == 2 ? 1 : -1
        let chase = pose == .play ? sin(.pi * min(1,max(0,(t-0.32)/0.58))) : 0
        let anchorWidth = pose.walking && pet.style == 0 ? side : w
        let rect = NSRect(x:bounds.midX-anchorWidth/2+direction*chase*side*0.07,
                          y:3+leap+chase*side*0.05,width:w,height:h)
        NSGraphicsContext.current?.imageInterpolation = pet.style == 2 ? .none : .high
        if pose == .sit {
            if let reaction { drawReaction(reaction) }
            else { drawSitter(attention) }
        } else if (pose == .look && lookRight) || (pose.walking && !lookRight) {
            NSGraphicsContext.saveGraphicsState()
            let flip = NSAffineTransform()
            flip.translateX(by:bounds.width,yBy:0)
            flip.scaleX(by:-1,yBy:1)
            flip.concat()
            image.draw(in:rect)
            NSGraphicsContext.restoreGraphicsState()
        } else { image.draw(in:rect) }
        if pose == .play {
            let u = min(1,t/1.2), bounce = u*3
            let phase = bounce-floor(bounce)
            let x = bounds.midX + direction*side*(0.29+0.18*sin(u * .pi))
            let y = 3+side*(0.077+0.36*(1-u)*4*phase*(1-phase))
            ball(CGPoint(x:x,y:y),side*0.076)
        }
        if pose == .paw && t < 1.45 {
            let attr:[NSAttributedString.Key:Any] = [.foregroundColor:NSColor(srgbRed:0.97,green:0.38,blue:0.44,alpha:min(1,(1.45-t)*3)),
                                                      .font:NSFont.systemFont(ofSize:side*0.14)]
            ("♥" as NSString).draw(at:CGPoint(x:rect.maxX-0.10*side,y:rect.minY+side*(0.69+0.12*t)),withAttributes:attr)
        }
        if !message.isEmpty { bubble(message,at:min(bounds.height-29,rect.maxY+4)) }
    }
}
