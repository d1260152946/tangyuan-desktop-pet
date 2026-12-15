import AppKit

enum TouchZone { case head, tail, body }
enum TouchReaction { case petting, flick }

extension PetView {
    func touchZone(at point:CGPoint) -> TouchZone {
        guard pose == .sit, !pet.hidden, pet.peek == nil, pet.yarn == nil else { return .body }
        let style = pet.style
        // Sprite alpha is measured from the top left. Ignore faint edge noise.
        func solid(_ image:NSImage,_ x:CGFloat,_ y:CGFloat) -> Bool {
            guard x >= 0, x < 1, y > 0, y <= 1,
                  let bitmap = image.representations.first as? NSBitmapImageRep else { return false }
            let px = Int(x*CGFloat(bitmap.pixelsWide)), py = Int((1-y)*CGFloat(bitmap.pixelsHigh))
            return (bitmap.colorAt(x:px,y:py)?.alphaComponent ?? 0) > 0.25
        }
        let transform = headTransform(attention)
        transform.invert()
        let headPoint = transform.transform(point), head = heads[style]
        if solid(head,headPoint.x/head.size.width,headPoint.y/head.size.height) { return .head }

        // The first three tails curl over the paws. Mochi's runs up behind its left flank.
        let rect = sitterRect
        let x = (point.x-rect.minX)/rect.width, y = (point.y-rect.minY)/rect.height
        let tip:CGFloat = [0.48,0.49,0.48,0.20][style]
        let top:CGFloat = [0.40,0.43,0.41,0.68][style]
        let inTail = style == 3 ? x < tip && y < top && y > 0.08 :
            x < tip && y < top && (x < 0.22 || y < 0.29-(x-0.22)*0.3)
        return inTail && solid(art[style][.sit]!,x,y) ? .tail : .body
    }

    func cancelTouch() {
        holdTimer?.invalidate()
        holdTimer = nil
        reactionTimer?.invalidate()
        reactionTimer = nil
        pressZone = .body
        rub = 0
        if reaction != nil { reaction = nil; needsDisplay = true }
    }

    func beginPetting() {
        guard pressed, !dragged, pressZone == .head, pose == .sit, !pet.hidden else { return }
        holdTimer?.invalidate()
        holdTimer = nil
        startReaction(.petting)
    }

    func startReaction(_ kind:TouchReaction) {
        pet.lastTouch = Date()
        pet.nextRoll = pet.lastTouch.addingTimeInterval(.random(in:24...62))
        reaction = kind
        reactionStart = CACurrentMediaTime()
        needsDisplay = true
        if reduced && kind == .petting { return }
        let timer = Timer(timeInterval:reduced ? 0.82 : 1/30,repeats:true) { [weak self] timer in
            guard let self, let kind = self.reaction else { timer.invalidate(); return }
            if kind == .flick && CACurrentMediaTime()-self.reactionStart >= 0.82 { self.cancelTouch() }
            else { self.needsDisplay = true }
        }
        RunLoop.main.add(timer,forMode:.common)
        reactionTimer = timer
    }

    func drawReaction(_ kind:TouchReaction) {
        let t = max(0,CACurrentMediaTime()-reactionStart)
        var face = Attention()
        switch kind {
        case .petting:
            let settle:CGFloat = reduced ? 1 : min(1,t/0.17)
            let sway:CGFloat = reduced ? 0 : sin(t*6.0)
            face.head = CGPoint(x:rub,y:settle*(0.61+0.35*sway))
            face.tilt = reduced ? 0 : settle*(sway*5-rub*8)
            face.blink = settle*(0.96+0.04*sway)
            drawSitter(face)
            let side = sizes[pet.sizeID]
            let progress:CGFloat = reduced ? 0.35 : (t/0.95).truncatingRemainder(dividingBy:1)
            let opacity = reduced ? 1 : min(1,(1-progress)*3)
            let pink = NSColor(srgbRed:0.97,green:0.36,blue:0.43,alpha:opacity)
            let point = CGPoint(x:sitterRect.maxX-side*0.13,y:sitterRect.maxY-side*0.1+progress*side*0.19)
            ("♥" as NSString).draw(at:point,withAttributes:[.font:NSFont.systemFont(ofSize:side*0.15),.foregroundColor:pink])
        case .flick:
            let glance:CGFloat = reduced ? 1 : min(1,t/0.11,max(0,(0.82-t)/0.22))
            face.eyes = CGPoint(x:-glance,y:-0.56*glance)
            face.head = CGPoint(x:-glance,y:-0.4*glance)
            face.tilt = reduced ? 0 : 11*glance
            face.blink = 0.39*glance
            let phase = t < 0.3 ? t/0.3 : min(1,(t-0.3)/0.52)
            let wave = sin(phase * .pi)
            let lift:CGFloat = reduced ? 0 : wave*wave * (t < 0.3 ? 1 : 0.57)
            drawSitter(face,tailLift:lift)
        }
    }

    // Keep the paws still. The two halves meet exactly along the vertical hinge.
    func drawFlickingBody(_ image:NSImage,in rect:NSRect,lift:CGFloat) {
        let mochi = pet.style == 3
        let hinge = (rect.minX + rect.width*(mochi ? 0.20 : 0.36)).rounded()
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect:CGRect(x:hinge,y:0,width:bounds.width-hinge,height:bounds.height)).addClip()
        image.draw(in:rect)
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect:CGRect(x:0,y:0,width:hinge,height:bounds.height)).addClip()
        let context = NSGraphicsContext.current!.cgContext
        context.translateBy(x:hinge,y:0)
        let stretch:CGFloat = mochi ? 0.16 : -0.12
        context.concatenate(CGAffineTransform(a:1+stretch*lift,b:-0.40*lift,c:0,d:1,tx:0,ty:0))
        context.translateBy(x:-hinge,y:0)
        image.draw(in:rect)
        NSGraphicsContext.restoreGraphicsState()
    }
}
