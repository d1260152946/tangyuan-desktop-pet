import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let res = root.appendingPathComponent("汤圆桌宠.app/Contents/Resources")
let heads = CommandLine.arguments.contains("--heads")
let names = ["手绘", "羊毛毡", "像素", "糯米团"]
let extra = CommandLine.arguments.contains("--extra")
let walk = CommandLine.arguments.contains("--walk")
let poses = walk ? ["step0", "step1", "step2", "step3"] : extra ? ["look", "perch", "belly", "fish"] : ["sit", "paw", "nap", "play"]
func writePNG(_ cg: CGImage, _ path: URL) throws {
    let bitmap = NSBitmapImageRep(cgImage: cg)
    try bitmap.representation(using: .png, properties: [:])!.write(to: path)
}
for style in CommandLine.arguments.dropFirst().compactMap({Int($0)}) {
    let url = root.appendingPathComponent(heads ? "原画/注视头部.png" : "原画/\(names[style])\(walk ? "-走路" : extra ? "-新动作" : "").png")
    let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
    let cg = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    let w = cg.width, h = cg.height
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(cg, in: CGRect(x:0,y:0,width:w,height:h))
    let rgba = ctx.data!.assumingMemoryBound(to: UInt8.self)
    let p = (0..<(w*h)).map { rgba[4*$0+3] }
    var seen = [Bool](repeating:false,count:w*h)
    var boxes = [CGRect](repeating:.zero,count:4)
    for i in 0 ..< w*h where !seen[i] && p[i] > 60 {
        var queue = [i], next = 0
        seen[i] = true
        var x1 = w, x2 = 0, y1 = h, y2 = 0
        while next < queue.count {
            let j = queue[next], x = j % w, y = j / w
            next += 1
            x1 = min(x1,x); x2 = max(x2,x); y1 = min(y1,y); y2 = max(y2,y)
            for k in [j-1,j+1,j-w,j+w] where k >= 0 && k < w*h && !seen[k] && p[k] > 60 && abs(k % w - x) <= 1 {
                queue.append(k); seen[k] = true
            }
        }
        guard next > w*h/1000 else { continue }
        let slot = (x1+x2 >= w ? 1 : 0) + (y1+y2 >= h ? 2 : 0)
        let rect = CGRect(x: x1, y: y1, width: x2-x1+1, height: y2-y1+1)
        print(names[style], poses[slot], rect, next)
        boxes[slot] = boxes[slot].isEmpty ? rect : boxes[slot].union(rect)
    }
    guard boxes.allSatisfy({!$0.isEmpty}) else { print("Check components"); exit(1) }
    for (i,rect) in boxes.enumerated() {
        let crop = rect.insetBy(dx: -6, dy: -6).intersection(CGRect(x:0,y:0,width:w,height:h))
        let sprite = cg.cropping(to: crop)!
        if heads {
            try writePNG(sprite, res.appendingPathComponent("\(i)-head.png"))
            continue
        }
        try writePNG(sprite, res.appendingPathComponent("\(style)-\(poses[i]).png"))
        if !walk && !extra && style == 0 && i == 0 {
            let iconDir = root.appendingPathComponent("源码/Pet.iconset")
            try FileManager.default.createDirectory(at:iconDir,withIntermediateDirectories:true)
            for n in [16,32,128,256,512] {
                for factor in [1,2] {
                    let size = n*factor
                    let context = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
                    context.interpolationQuality = .high
                    let scale = 0.95 * CGFloat(size) / max(crop.width,crop.height)
                    let a = crop.width * scale, b = crop.height * scale
                    context.draw(sprite, in:CGRect(x:(CGFloat(size)-a)/2,y:(CGFloat(size)-b)/2,width:a,height:b))
                    let suffix = factor == 2 ? "@2x" : ""
                    try writePNG(context.makeImage()!,iconDir.appendingPathComponent("icon_\(n)x\(n)\(suffix).png"))
                }
            }
        }
    }
}
