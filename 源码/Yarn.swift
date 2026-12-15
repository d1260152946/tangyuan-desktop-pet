import AppKit

// A small transparent stage on one display. Neither the real window nor the
// pointer is moved; both live outside the toy's coordinate space.
struct YarnLayout {
    let frame:NSRect
    let lip:CGFloat
    let floor:CGFloat
    let catX:CGFloat
    let direction:CGFloat
    let radius:CGFloat
    let farX:CGFloat

    var shelf:CGPoint { CGPoint(x:catX+30*direction,y:lip+radius) }

    init?(window:NSRect,screen:NSRect,side:CGFloat) {
        let span = window.intersection(screen)
        let edge = window.maxY
        let above = min(side*0.80,screen.maxY-edge)
        let drop = min(145,edge-screen.minY-18)
        guard !span.isNull, span.width >= 190, above >= max(56,side*0.43), drop >= 75 else { return nil }
        let x = span.midX
        let right = screen.maxX-x, left = x-screen.minX
        let sign:CGFloat = right >= left ? 1 : -1
        let reach = min(238,max(right,left)-36)
        let behind = min(side*0.54+9,min(right,left))
        let front = min(reach+36,max(right,left))
        guard reach >= 153, behind >= 46 else { return nil }
        let base = edge-drop-17
        let rect = NSRect(x:sign>0 ? x-behind : x-front,y:base,width:behind+front,height:edge+above-base)
        frame = rect
        lip = edge-base
        radius = max(8,min(13,side*0.085))
        floor = radius+4
        catX = x-rect.minX
        direction = sign
        farX = catX+reach*sign
    }
}

enum YarnPhase { case tap, fall, rolling, returning, retrieve, finished }

struct YarnGame {
    let layout:YarnLayout
    let started:TimeInterval
    private(set) var phase:YarnPhase = .tap
    private(set) var ball:CGPoint
    private(set) var cat:CGPoint
    private(set) var elapsed:TimeInterval = 0
    private(set) var turns:CGFloat = 0
    private(set) var returns = 0
    private(set) var ballVisible = true
    private var began:TimeInterval
    private var last:TimeInterval
    private var velocity:CGFloat = 0
    private var priorPointer:CGPoint?
    private var lastPush = -Double.infinity
    private var pickup = CGPoint.zero

    init(layout:YarnLayout, started:TimeInterval) {
        self.layout = layout
        self.started = started
        began = started
        last = started
        ball = layout.shelf
        cat = CGPoint(x:layout.catX,y:layout.lip)
    }

    mutating func advance(pointer:CGPoint,time:TimeInterval) {
        defer { priorPointer = pointer; last = time }
        if phase == .finished { return }
        if time-started >= 20 { phase = .finished; return }
        elapsed = max(0,time-began)
        let d = layout.direction, lip = layout.lip
        let dt = CGFloat(min(0.05,max(0,time-last)))
        let oldX = ball.x
        switch phase {
        case .tap:
            let clock = CGFloat(elapsed)
            let t = min(1,clock/1.03)
            let nudge:CGFloat = t<0.38 ? 0 : (t<0.76 ? 8 : 17)
            ball = CGPoint(x:layout.shelf.x+(nudge+4*t)*d,y:layout.shelf.y)
            if clock >= 1.03 { phase = .fall; began = time }
        case .fall:
            let u = CGFloat(min(1,elapsed/0.75))
            let height = layout.shelf.y-layout.floor
            let drop:CGFloat
            if u <= 0.72 { drop = height*(1-pow(u/0.72,2)) }
            else { drop = sin(.pi*(u-0.72)/0.28)*height*0.16 }
            ball = CGPoint(x:layout.shelf.x+(21+60*u)*d,y:layout.floor+drop)
            if u >= 1 { ball.y = layout.floor; phase = .rolling; began = time; velocity = 108*d }
        case .rolling:
            if let priorPointer, time-lastPush >= 0.16 {
                let delta = CGPoint(x:pointer.x-priorPointer.x,y:pointer.y-priorPointer.y)
                let length = hypot(delta.x,delta.y)
                if length >= 4, length <= 130, abs(delta.x) >= 3 {
                    let u = max(0,min(1,((ball.x-priorPointer.x)*delta.x+(ball.y-priorPointer.y)*delta.y)/(length*length)))
                    let gap = hypot(ball.x-priorPointer.x-u*delta.x,ball.y-priorPointer.y-u*delta.y)
                    if gap <= layout.radius+10 {
                        velocity = (delta.x < 0 ? -1 : 1)*min(390,240+length*2)
                        lastPush = time
                    }
                }
            }
            ball.x += velocity*dt
            velocity *= exp(-1.85*dt)
            if (ball.x-layout.farX)*d > 0 {
                ball.x = layout.farX
                velocity = -abs(velocity)*d*0.28
                // A wall rebound is not a return from the player.
            }
            let nearShelf = (ball.x-layout.shelf.x)*d <= 7
            if nearShelf && time-lastPush < 3 {
                returns += 1
                pickup = ball
                phase = .returning; began = time
            } else if elapsed >= 4.4 {
                pickup = ball
                phase = .retrieve; began = time
            } else if nearShelf {
                ball.x = layout.shelf.x+7*d
                velocity = 0
            }
        case .returning:
            let u = CGFloat(min(1,elapsed/0.58)), smooth = u*u*(3-2*u)
            ball = CGPoint(x:pickup.x+(layout.shelf.x-pickup.x)*smooth,
                           y:pickup.y+(layout.shelf.y-pickup.y)*smooth+sin(.pi*u)*17)
            if u >= 1 {
                if returns >= 2 { phase = .finished }
                else { phase = .tap; began = time }
            }
        case .retrieve:
            let u = CGFloat(min(1,elapsed/0.74))
            let land = max(layout.floor-layout.radius,2)
            let mouthReach = max(12,min(27,(layout.frame.height-lip)*0.23))
            let landingX = pickup.x-mouthReach*d
            cat = CGPoint(x:layout.catX+(landingX-layout.catX)*u,
                          y:lip+(land-lip)*u+sin(.pi*u)*24)
            if u >= 1 {
                let lift = CGFloat(min(1,(elapsed-0.74)/0.23))
                ball = CGPoint(x:pickup.x-3*d*lift,y:pickup.y+layout.radius*1.45*lift)
            }
            if elapsed >= 1.08 { ballVisible = false; phase = .finished }
        case .finished: break
        }
        turns -= (ball.x-oldX)/layout.radius
    }
}

struct YarnVisit {
    var game:YarnGame
    let home:NSRect
    let owner:pid_t
    let window:NSRect
    let ignoredMouse:Bool
}

extension Pet {
    @discardableResult
    func beginYarn(window:NSRect,screen:NSRect,owner:pid_t,pointer:NSPoint,time:TimeInterval) -> Bool {
        guard yarn == nil, peek == nil, canPeek,
              let stage = YarnLayout(window:window,screen:screen,side:sizes[sizeID]),
              !stage.frame.insetBy(dx:-10,dy:-10).contains(pointer) else { return false }
        stopWalking()
        yarn = YarnVisit(game:YarnGame(layout:stage,started:time),home:panel.frame,owner:owner,
                         window:window,ignoredMouse:panel.ignoresMouseEvents)
        panel.ignoresMouseEvents = true
        panel.setFrame(stage.frame,display:true)
        view.needsDisplay = true
        return true
    }

    func tryYarn(_ pointer:NSPoint,time:TimeInterval) {
        guard !checking, time >= nextYarn, canPeek, !view.reduced, !view.attention.nearby else { return }
        nextYarn = time+14
        guard let target = foregroundEdgeTarget() else { return }
        beginYarn(window:target.window,screen:target.screen,owner:target.owner,pointer:pointer,time:time)
    }

    func advanceYarn(_ p:NSPoint,time:TimeInterval) {
        guard var visit = yarn else { return }
        guard canPeek else { endYarn(); return }
        let f = visit.game.layout.frame
        visit.game.advance(pointer:CGPoint(x:p.x-f.minX,y:p.y-f.minY),time:time)
        if visit.game.phase == .finished { endYarn(); return }
        yarn = visit
        view.needsDisplay = true
    }

    func validateYarnTarget() {
        guard let visit = yarn else { return }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier != visit.owner ||
            frontRect(pid:visit.owner) != visit.window { endYarn() }
    }

    func endYarn() {
        guard let visit = yarn else { return }
        yarn = nil
        panel.setFrame(visit.home,display:true)
        panel.ignoresMouseEvents = visit.ignoredMouse
        let now = CACurrentMediaTime()
        nextYarn = now+Double.random(in:160...235)
        nextPeek = max(nextPeek,now+35)
        view.needsDisplay = true
    }
}

extension PetView {
    func drawYarn(_ game:YarnGame) {
        let f = game.layout
        let retr = game.phase == .retrieve
        let tap = game.phase == .tap
        let t = CGFloat(game.elapsed)
        let flick = tap ? max(0,sin(.pi*min(1,max(0,(t-0.12)/0.26))),
                               sin(.pi*min(1,max(0,(t-0.59)/0.37)))) : 0
        let pose:Pose = retr ? .play : (flick>0.27 ? .paw : (tap ? .sit : .look))
        let img = art[pet.style][pose]!
        let lookAngle:CGFloat = pose == .look ? -34*f.direction : 0
        let angle = lookAngle * .pi / 180
        let viewHeight = img.size.height*abs(cos(angle))+img.size.width*abs(sin(angle))
        let limit = min(sizes[pet.sizeID]*0.83,bounds.maxY-f.lip-5)
        let scale = limit/max(img.size.width,viewHeight)
        let w = img.size.width*scale, h = img.size.height*scale
        let shift = f.direction*(8*flick+(game.phase == .fall ? 6 : 0))
        let step = retr ? 0 : (pose == .look ? 15 : 7)
        NSGraphicsContext.saveGraphicsState()
        if !retr {
            NSBezierPath(rect:NSRect(x:0,y:f.lip,width:bounds.width,height:bounds.maxY-f.lip)).addClip()
        }
        NSGraphicsContext.current?.imageInterpolation = pet.style == 2 ? .none : .high
        let x = game.cat.x+shift, y = game.cat.y-CGFloat(step)+flick*5
        let transform = NSAffineTransform()
        transform.translateX(by:x,yBy:y)
        if retr {
            transform.rotate(byDegrees: f.direction * -17 * sin(.pi*min(1,t/0.74)))
            let original:CGFloat = pet.style == 2 ? 1 : -1
            if f.direction != original { transform.scaleX(by:-1,yBy:1) }
        } else if pose == .look {
            transform.rotate(byDegrees:lookAngle)
            if f.direction > 0 { transform.scaleX(by:-1,yBy:1) }
        }
        transform.concat()
        img.draw(in:NSRect(x:-w/2,y:0,width:w,height:h))
        NSGraphicsContext.restoreGraphicsState()
        if game.ballVisible {
            NSGraphicsContext.saveGraphicsState()
            let spin = NSAffineTransform()
            spin.translateX(by:game.ball.x,yBy:game.ball.y)
            spin.rotate(byRadians:game.turns)
            spin.concat()
            ball(.zero,f.radius)
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
