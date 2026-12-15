import AppKit

// Each rig is measured in source pixels from the upper left. Eyes are local
// to the head, while the head placement and neck cut are local to the sitter.
struct FaceRig {
    let cx:CGFloat, top:CGFloat, width:CGFloat, neck:CGFloat
    let left:CGPoint, right:CGPoint, rx:CGFloat, ry:CGFloat
    static let rigs:[FaceRig] = [
        .init(cx:327,top:0,width:378,neck:228,left:.init(x:230,y:265),right:.init(x:386,y:265),rx:36,ry:31),
        .init(cx:320,top:0,width:386,neck:219,left:.init(x:211,y:248),right:.init(x:371,y:249),rx:34,ry:30),
        .init(cx:332,top:0,width:352,neck:215,left:.init(x:199,y:285),right:.init(x:394,y:285),rx:48,ry:39),
        .init(cx:328,top:-2,width:434,neck:300,left:.init(x:207,y:287),right:.init(x:387,y:287),rx:44,ry:38)
    ]
}

extension PetView {
    var sitterRect:NSRect {
        let s = art[pet.style][.sit]!.size
        let scale = sizes[pet.sizeID]/max(s.width,s.height)
        return CGRect(x:bounds.midX-s.width*scale/2,y:3,width:s.width*scale,height:s.height*scale)
    }
    var eyeCenter:CGPoint {
        let rig = FaceRig.rigs[pet.style], rect = sitterRect
        let factor = rect.width/art[pet.style][.sit]!.size.width
        let depth = rig.top + rig.left.y * rig.width / heads[pet.style].size.width
        return CGPoint(x:rect.minX+rig.cx*factor,y:rect.maxY-depth*factor)
    }

    // One span per opaque scanline. This excludes the empty corners and the
    // unused space for speech bubbles from the 80-point proximity zone.
    func distanceFromCat(_ local:CGPoint) -> CGFloat {
        let key = pet.style * sizes.count + pet.sizeID
        if pose.walking {
            let side = sizes[pet.sizeID]
            return hypot(max(0,abs(local.x-bounds.midX)-side/2),max(0,abs(local.y-side*0.39)-side*0.39))
        }
        if !bounds.insetBy(dx:-81,dy:-81).contains(local) { return .infinity }
        if spans[key] == nil {
            let w = Int(bounds.width), h = Int(bounds.height)
            let bmp = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:w*4,bitsPerPixel:32)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bmp)
            NSColor.clear.setFill()
            bounds.fill(using:.copy)
            drawSitter(Attention())
            NSGraphicsContext.restoreGraphicsState()
            let data = bmp.bitmapData!
            var rows:[(CGFloat,CGFloat,CGFloat)] = []
            for y in 0..<h {
                var a = w, b = -1
                for x in 0..<w where data[(y*w+x)*4+3] > 72 {
                    a = min(a,x); b = max(b,x)
                }
                if b >= a { rows.append((CGFloat(a),CGFloat(b+1),CGFloat(h-y)-0.5)) }
            }
            spans[key] = rows
        }
        var squared = CGFloat.infinity
        for (a,b,y) in spans[key]! {
            let dx = max(0,a-local.x,local.x-b), dy = max(0,abs(y-local.y)-0.5)
            squared = min(squared,dx*dx+dy*dy)
        }
        return sqrt(squared)
    }

    func headTransform(_ state:Attention) -> NSAffineTransform {
        let style = pet.style, rig = FaceRig.rigs[style]
        let head = heads[style], rect = sitterRect
        let k = rect.width/art[style][.sit]!.size.width
        let scale = k * rig.width / head.size.width
        let pos = NSAffineTransform()
        let shift:CGFloat = reduced ? 0.3 : 1
        let neck = head.size.height*0.35
        pos.translateX(by:rect.minX+k*rig.cx+state.head.x*k*9*shift,
                       yBy:rect.maxY-k*rig.top-(head.size.height-neck)*scale+state.head.y*k*17*shift)
        pos.rotate(byDegrees:state.tilt)
        pos.scale(by:scale)
        pos.translateX(by:-head.size.width/2,yBy:-neck)
        return pos
    }

    func drawSitter(_ state:Attention,tailLift:CGFloat = 0) {
        let style = pet.style, rig = FaceRig.rigs[style]
        let body = art[style][.sit]!, head = heads[style]
        let rect = sitterRect, k = rect.width/body.size.width
        let cut = rect.maxY-k*rig.neck
        NSGraphicsContext.saveGraphicsState()
        let base = NSBezierPath(rect:NSRect(x:0,y:0,width:bounds.width,height:cut))
        if style == 3 {
            base.append(NSBezierPath(ovalIn:CGRect(x:rect.minX-20*k,y:rect.maxY-455*k,width:200*k,height:320*k)))
            base.append(NSBezierPath(ovalIn:CGRect(x:rect.minX+87*k,y:rect.maxY-492*k,width:474*k,height:316*k)))
        }
        base.addClip()
        if tailLift == 0 { body.draw(in:rect) }
        else { drawFlickingBody(body,in:rect,lift:tailLift) }
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        headTransform(state).concat()
        head.draw(in:CGRect(origin:.zero,size:head.size))
        let rot = -state.tilt * .pi/180
        let x = state.eyes.x*cos(rot)-state.eyes.y*sin(rot)
        let y = state.eyes.x*sin(rot)+state.eyes.y*cos(rot)
        for center in [rig.left,rig.right] {
            drawEye(at:CGPoint(x:center.x,y:head.size.height-center.y),rig:rig,style:style,x:x,y:y,blink:state.blink)
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawEye(at c:CGPoint,rig:FaceRig,style:Int,x:CGFloat,y:CGFloat,blink:CGFloat) {
        let rx = rig.rx, ry = rig.ry
        let dark = NSColor(srgbRed:0.15,green:0.095,blue:0.085,alpha:1)
        let fur = NSColor(srgbRed:0.26,green:0.16,blue:0.13,alpha:1)
        let full = NSRect(x:c.x-rx-3,y:c.y-ry-3,width:2*rx+6,height:2*ry+6)
        let mask = style == 2 ? NSBezierPath(roundedRect:full.insetBy(dx:-1,dy:-4),xRadius:21,yRadius:21) : NSBezierPath(ovalIn:full)
        fur.setFill()
        mask.fill()
        let openness = max(0,1-blink)
        let eye = NSBezierPath()
        let a = CGPoint(x:c.x-rx,y:c.y), b = CGPoint(x:c.x+rx,y:c.y)
        let bend = ry*0.44*blink
        let top = c.y-bend+ry*openness*(style == 3 ? 0.99 : 1.29)
        let bottom = c.y-bend-ry*openness*1.3
        eye.move(to:a)
        eye.curve(to:b,controlPoint1:CGPoint(x:a.x+rx*0.1,y:top),controlPoint2:CGPoint(x:b.x-rx*0.1,y:top))
        eye.curve(to:a,controlPoint1:CGPoint(x:b.x-rx*0.1,y:bottom),controlPoint2:CGPoint(x:a.x+rx*0.1,y:bottom))
        eye.close()
        NSGraphicsContext.saveGraphicsState()
        eye.addClip()
        NSColor(srgbRed:0.68,green:0.78,blue:0.84,alpha:1).setFill()
        full.fill()
        let center = CGPoint(x:c.x+x*rx*0.34,y:c.y+y*ry*0.34)
        func disc(_ p:CGPoint,_ r:CGFloat) -> NSBezierPath {
            let square = NSRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r)
            return style == 2 ? NSBezierPath(roundedRect:square,xRadius:r*0.25,yRadius:r*0.25) : NSBezierPath(ovalIn:square)
        }
        let iris = disc(center,rx*0.94)
        let blue = NSColor(srgbRed:0.39,green:0.67,blue:0.86,alpha:1)
        if style < 2 {
            NSGradient(starting:blue,ending:NSColor(srgbRed:0.08,green:0.11,blue:0.19,alpha:1))?.draw(in:iris,angle:90)
        } else { blue.setFill(); iris.fill() }
        let pupil = CGPoint(x:center.x+x*rx*0.06,y:center.y+ry*0.11+y*ry*0.06)
        NSColor(srgbRed:0.10,green:0.075,blue:0.087,alpha:1).setFill()
        disc(pupil,rx*(style == 3 ? 0.79 : 0.64)).fill()
        NSColor.white.setFill()
        disc(CGPoint(x:pupil.x-rx*0.22,y:pupil.y+ry*0.34),rx*0.20).fill()
        if style < 2 { disc(CGPoint(x:pupil.x+rx*0.35,y:pupil.y+ry*0.08),rx*0.073).fill() }
        NSGraphicsContext.restoreGraphicsState()
        dark.setStroke()
        eye.lineWidth = 3+blink*3
        eye.stroke()
    }
}
