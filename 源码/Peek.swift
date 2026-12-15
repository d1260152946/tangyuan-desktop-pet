import AppKit

struct PeekLayout {
    let frame: NSRect
    let edgeY: CGFloat
    let rise: CGFloat
    var anchor: NSPoint { NSPoint(x:frame.midX,y:edgeY+min(32,rise/2)) }

    init?(window:NSRect, screen:NSRect, panel:NSSize, side:CGFloat) {
        let span = window.intersection(screen)
        let lip = window.maxY
        let headroom = screen.maxY-lip
        guard !span.isNull, span.width >= max(120,side*0.7),
              lip >= screen.minY+24, headroom >= side*0.45 else { return nil }
        let center = min(span.maxX-side*0.3,max(span.minX+side*0.3,span.maxX-64))
        let x = max(screen.minX,min(center-panel.width/2,screen.maxX-panel.width))
        let y = lip-8
        frame = NSRect(x:x,y:y,width:panel.width,height:min(panel.height,screen.maxY-y))
        edgeY = lip
        rise = frame.maxY-lip
    }
}

enum PeekPose { case ears, face, belly, finished }

struct PeekGame {
    static let bellyDuration: TimeInterval = 1.65
    let layout: PeekLayout
    let started: TimeInterval
    private(set) var pose: PeekPose = .ears
    private(set) var caught = 0
    private(set) var bellyElapsed: TimeInterval = 0
    private var awaySince: TimeInterval?
    private var caughtAt: TimeInterval?

    init(layout:PeekLayout, started:TimeInterval) { self.layout = layout; self.started = started }

    mutating func advance(distance:CGFloat, time:TimeInterval) {
        if pose == .finished { return }
        if pose == .belly {
            if let caughtAt {
                bellyElapsed = max(0,time-caughtAt)
                if bellyElapsed >= Self.bellyDuration { pose = .finished }
            }
            return
        }
        if time-started >= 15 { pose = .finished; return }
        if pose == .face && distance <= 58 {
            caught += 1
            caughtAt = time
            awaySince = nil
            pose = caught == 3 ? .belly : .ears
        } else if pose == .ears {
            if distance >= 105 {
                if awaySince == nil { awaySince = time }
                if time-(awaySince ?? time) >= 0.42 { pose = .face }
            } else { awaySince = nil }
        }
    }
}

struct PeekVisit {
    var game: PeekGame
    let home: NSRect
    let owner: pid_t
    let window: NSRect
    let ignoredMouse: Bool
}

extension Pet {
    var canPeek: Bool {
        companion && autoWalk && !hidden && !sleeping && deadline == nil && timeout == nil &&
        !view.pressed && !view.dragged && stroll == nil && !requestedStroll && view.pose == .sit
    }

    @discardableResult
    func beginPeek(window:NSRect, screen:NSRect, owner:pid_t, pointer:NSPoint,
                   time:TimeInterval) -> Bool {
        guard peek == nil, canPeek, let layout = PeekLayout(window:window,screen:screen,panel:panelSize,side:sizes[sizeID]),
              hypot(pointer.x-layout.anchor.x,pointer.y-layout.anchor.y) >= 105 else { return false }
        stopWalking()
        peek = PeekVisit(game:PeekGame(layout:layout,started:time),home:panel.frame,owner:owner,
                         window:window,ignoredMouse:panel.ignoresMouseEvents)
        panel.ignoresMouseEvents = true
        panel.setFrame(layout.frame,display:true)
        view.needsDisplay = true
        return true
    }

    func tryPeek(_ pointer:NSPoint, time:TimeInterval) {
        guard !checking, canPeek, time >= nextPeek, !view.attention.nearby else { return }
        nextPeek = time + 12
        guard let screen = panel.screen?.visibleFrame,
              let foreground = NSWorkspace.shared.frontmostApplication,
              foreground.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let window = frontRect(pid:foreground.processIdentifier) else { return }
        beginPeek(window:window,screen:screen,owner:foreground.processIdentifier,pointer:pointer,time:time)
    }

    func advancePeek(_ pointer:NSPoint, time:TimeInterval) {
        guard var visit = peek else { return }
        guard canPeek else { endPeek(); return }
        let old = visit.game.pose, p = visit.game.layout.anchor
        visit.game.advance(distance:hypot(pointer.x-p.x,pointer.y-p.y),time:time)
        if visit.game.pose == .finished { endPeek(); return }
        peek = visit
        if visit.game.pose != old || (visit.game.pose == .belly && !view.reduced) {
            view.needsDisplay = true
        }
    }

    func validatePeekTarget() {
        guard let visit = peek else { return }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == visit.owner,
              frontRect(pid:visit.owner) == visit.window else { endPeek(); return }
    }

    func endPeek() {
        guard let visit = peek else { return }
        peek = nil
        panel.setFrame(visit.home,display:true)
        panel.ignoresMouseEvents = visit.ignoredMouse
        nextPeek = CACurrentMediaTime() + Double.random(in:150...230)
        view.needsDisplay = true
    }
}

extension PetView {
    func drawPeek(_ game:PeekGame) {
        let lip = game.layout.edgeY-game.layout.frame.minY
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(rect:NSRect(x:0,y:lip,width:bounds.width,height:max(0,bounds.height-lip))).addClip()
        NSGraphicsContext.current?.imageInterpolation = pet.style == 2 ? .none : .high
        let rect = sitterRect, eyesDepth = rect.maxY-eyeCenter.y
        let height = game.pose == .ears ? max(6,eyesDepth*0.52) : eyesDepth+rect.height*0.1
        let exposed = min(game.layout.rise,height)
        let t = game.pose == .belly ? (reduced ? PeekGame.bellyDuration : game.bellyElapsed) : 0
        // Start at the exact peeking face. Blink and duck before springing up.
        let dip = rect.height * 0.06
        if t < 0.12 {
            var face = Attention()
            face.blink = CGFloat(t/0.12)
            let slide = NSAffineTransform()
            slide.translateX(by:0,yBy:lip+exposed-dip*face.blink-rect.maxY)
            slide.concat()
            drawSitter(face)
            return
        }
        drawPeekRoll(t,lip:lip,exposed:exposed-dip)
    }

    private func drawPeekRoll(_ time:TimeInterval, lip:CGFloat, exposed:CGFloat) {
        func ease(_ start:TimeInterval, _ end:TimeInterval) -> CGFloat {
            let u = CGFloat(min(1,max(0,(time-start)/(end-start))))
            return u*u*(3-2*u)
        }
        let rise = ease(0.12,0.47), land = ease(0.47,0.74)
        let turn = ease(0.23,0.68), flip = ease(0.39,0.49)
        let rebound = ease(0.74,0.96), settle = ease(0.96,1.23)
        let squash = 0.11*(ease(0.60,0.74)-rebound) - 0.04*(rebound-settle)
        let rock = 43*turn - 54*ease(0.68,0.96) + 16*settle - 7*ease(1.23,1.43) + 2*ease(1.43,1.65)

        // The raised paw and belly have different natural body angles. Blend
        // them briefly at the apex, keeping the roll moving through the switch.
        func draw(_ pose:Pose, degrees:CGFloat, opacity:CGFloat) {
            guard opacity > 0 else { return }
            let image = art[pet.style][pose]!, side = sizes[pet.sizeID]
            let w = image.size.width*(1+squash*0.5), h = image.size.height*(1-squash)
            let radians = degrees * .pi/180
            let c = abs(cos(radians)), s = abs(sin(radians))
            let boxW = w*c+h*s, boxH = h*c+w*s
            // Leave room for the rotated silhouette even on a shallow window edge.
            let room = bounds.maxY-lip-2
            let scale = min(side/max(image.size.width,image.size.height),room/boxH,(bounds.width-2)/boxW)
            let air = min(room-boxH*scale, side*(0.16*(rise-land)+0.045*(rebound-settle)))
            let y = (exposed-h*scale/2)*(1-rise) + (2+boxH*scale/2)*rise + air
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            let transform = NSAffineTransform()
            transform.translateX(by:bounds.midX,yBy:lip+y)
            transform.rotate(byDegrees:degrees)
            transform.scale(by:scale)
            transform.concat()
            image.draw(in:NSRect(x:-w/2,y:-h/2,width:w,height:h),from:.zero,
                       operation:opacity < 1 ? .plusLighter : .sourceOver,fraction:opacity)
        }
        draw(.paw,degrees:70*turn,opacity:1-flip)
        draw(.belly,degrees:rock,opacity:flip)
    }
}
