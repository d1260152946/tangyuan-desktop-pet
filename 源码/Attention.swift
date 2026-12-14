import AppKit
import QuartzCore

// Offsets are in the unrotated head frame. Interpolate between compass rays
// rather than switching pictures at sector boundaries.
struct Attention {
    var eyes = CGPoint.zero, head = CGPoint.zero
    var tilt:CGFloat = 0, blink:CGFloat = 0
    var nearby = false
    private var stamp:TimeInterval?
    private var anchor:CGPoint?
    private var blinkAt = Double.infinity
    private var blinkStart = -Double.infinity
    var animating = false

    mutating func update(point:CGPoint, center:CGPoint, gap:CGFloat, time:TimeInterval, reduced:Bool) -> Bool {
        let old = self
        let dt = min(0.06,max(0.001,time-(stamp ?? time-1/60)))
        stamp = time
        nearby = gap <= 80
        let dx = point.x-center.x, dy = point.y-center.y
        let angle = atan2(dy,dx)
        let range = nearby ? min(1,hypot(dx,dy)/14) : 0
        let radius = range * (0.64+0.36*min(1,max(0,1-gap/80)))
        let eyeTarget = CGPoint(x:cos(angle)*radius,y:sin(angle)*radius)
        let octant = (angle + 2 * .pi) / (.pi/4)
        let i = Int(floor(octant)) % 8, mix = octant-floor(octant)
        let tiltAngles:[CGFloat] = [-11,-13,0,13,11,8,0,-8]
        let tiltTarget = (tiltAngles[i]*(1-mix)+tiltAngles[(i+1)%8]*mix) * radius *
            (gap <= 20 ? 1 : max(0.4,1-(gap-20)/85)) * (reduced ? 0.25 : 1)
        func approach(_ from:CGFloat,_ target:CGFloat,_ rate:CGFloat) -> CGFloat {
            let value = target+(from-target)*exp(-rate*dt)
            return abs(target-value)<0.002 ? target : value
        }
        eyes = CGPoint(x:approach(eyes.x,eyeTarget.x,32),y:approach(eyes.y,eyeTarget.y,32))
        head = CGPoint(x:approach(head.x,eyeTarget.x,10),y:approach(head.y,eyeTarget.y,10))
        tilt = approach(tilt,tiltTarget,9)
        if !nearby {
            anchor = nil
            blinkAt = .infinity
        } else if anchor == nil || hypot(point.x-anchor!.x,point.y-anchor!.y)>4 {
            anchor = point
            blinkAt = time+2
        }
        if time >= blinkAt {
            blinkStart = time
            blinkAt = time+5
        }
        let phase = min(1,max(0,(time-blinkStart)/0.52))
        blink = phase == 1 ? 0 : pow(sin(.pi*phase),2)
        animating = eyes != eyeTarget || head != eyeTarget || tilt != tiltTarget || phase < 1
        return old.eyes != eyes || old.head != head || old.tilt != tilt || old.blink != blink
    }
}

struct Stroll {
    let start:CGPoint
    let offset:CGFloat
    let began:TimeInterval
    var duration:TimeInterval { Double(abs(offset))/76 }
    func sample(_ time:TimeInterval) -> (x:CGFloat,right:Bool,phase:Int,finished:Bool) {
        let progress = min(2,max(0,(time-began)/duration))
        let u = 1-abs(1-progress)
        let velocityRamp = u*u*(3-2*u)
        let span = progress < 1 ? velocityRamp : 2-velocityRamp
        return (start.x+offset*velocityRamp,(offset>0) == (progress<1),Int(span*abs(offset)/16)%4,progress>=2)
    }
}

extension Pet {
    var companion:Bool { !watch && !perched && (!sleeping || idleNap) }
    func scheduleStroll(from now:TimeInterval = CACurrentMediaTime()) {
        nextStroll = now + .random(in:40...72)
        requestedStroll = false
    }
    func startStroll(time:TimeInterval, frame:NSRect) {
        let x = panel.frame.minX
        let right = frame.maxX-panel.frame.maxX, left = x-frame.minX
        let length = min(max(left,right),CGFloat.random(in:110...180))
        guard length > 30 else { scheduleStroll(from:time); return }
        let sign:CGFloat = right < length ? -1 : (left < length || Bool.random() ? 1 : -1)
        stroll = Stroll(start:panel.frame.origin,offset:sign*length,began:time)
        scheduleStroll(from:time)
    }
    func accompany(_ p:CGPoint, time:TimeInterval, now:Date) {
        let local = CGPoint(x:p.x-panel.frame.minX,y:p.y-panel.frame.minY)
        let gap = view.distanceFromCat(local)
        let close = gap <= 80
        if sleeping && idleNap && autoWalk && time >= nextStroll {
            sleeping = false
            idleNap = false
            lastTouch = now
            rest()
        }
        if close {
            if !requestedStroll { nextStroll = max(nextStroll,time+12) }
            if stroll != nil { stopWalking(); scheduleStroll(from:time) }
            if (sleeping && idleNap) || automaticBelly {
                sleeping = false
                idleNap = false
                rest()
            }
            lastTouch = now
            pointerTime = now
        }
        guard timeout == nil, !sleeping else { return }
        if !close && (requestedStroll || autoWalk) && time >= nextStroll && stroll == nil,
           let screen = panel.screen ?? NSScreen.main {
            startStroll(time:time,frame:screen.visibleFrame)
        }
        if let walk = stroll {
            let step = walk.sample(time)
            panel.setFrameOrigin(NSPoint(x:step.x.rounded(),y:walk.start.y))
            if step.finished {
                stopWalking()
                scheduleStroll(from:time)
            } else {
                let frame = Pose.steps[view.reduced ? 0 : step.phase]
                if view.pose != frame || view.lookRight != step.right {
                    view.lookRight = step.right
                    view.show(frame)
                }
                driver(true)
            }
            return
        }
        guard view.pose == .sit else { return }
        if view.attention.update(point:local,center:view.eyeCenter,gap:gap,time:time,reduced:view.reduced) {
            view.needsDisplay = true
        }
        driver(view.attention.animating)
    }
}
