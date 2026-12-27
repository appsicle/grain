// Finder draws both icons and their names. Only the artwork is part of the backdrop.
import AppKit

let width = 620, height = 374
let canvas = NSRect(x: 0, y: 0, width: width, height: height)
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
func rgb(_ hex:Int, _ alpha:CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16)/255, green: CGFloat((hex >> 8) & 255)/255,
            blue: CGFloat(hex & 255)/255, alpha: alpha)
}
let ink = rgb(0x101831)
let accent = rgb(0x1744ff)

func label(_ text:String, _ size:CGFloat, _ weight:NSFont.Weight, _ kern:CGFloat, _ color:NSColor) -> NSAttributedString {
    NSAttributedString(string:text, attributes:[
        .font: NSFont.systemFont(ofSize:size, weight:weight), .foregroundColor:color, .kern:kern])
}
func center(_ text:NSAttributedString, x:CGFloat = 310, topY:CGFloat) {
    let size = text.size()
    text.draw(at:NSPoint(x:(x - size.width/2).rounded(),y:(374 - topY - size.height/2).rounded()))
}
func glow(_ x:CGFloat, _ y:CGFloat, _ radius:CGFloat, _ color:NSColor) {
    let p = NSPoint(x:x,y:y)
    NSGradient(starting:color,ending:color.withAlphaComponent(0))!
        .draw(fromCenter:p,radius:0,toCenter:p,radius:radius,options:[])
}
func draw() {
    NSGradient(colors:[rgb(0xd5e4fc),rgb(0xf5f9ff),rgb(0xe9f1fe),rgb(0xd8e5fa)])!
        .draw(in:canvas,angle:14)
    glow(-10, 322, 244, rgb(0xc7f8ff,0.95))
    glow(88, 42, 205, rgb(0xc5ccfd,0.62))
    glow(552, 369, 206, rgb(0xe4d3ff,0.83))
    glow(579, 29, 225, rgb(0xadf3ff,0.75))
    glow(308, 184, 260, rgb(0xffffff,0.95))
    // Reflections along the outer edge of the glass.
    for mirror in [false,true] {
        NSGraphicsContext.saveGraphicsState()
        if mirror {
            NSAffineTransform(transform:AffineTransform(m11:-1,m12:0,m21:0,m22:-1,tX:620,tY:374)).concat()
        }
        for i in 0...2 {
            let d = CGFloat(i) * 11
            let curve = NSBezierPath()
            curve.move(to:NSPoint(x:-24,y:25+d))
            curve.curve(to:NSPoint(x:112-d,y:395),controlPoint1:NSPoint(x:6-d,y:200),
                        controlPoint2:NSPoint(x:115-d,y:247))
            curve.line(to:NSPoint(x:-25,y:410))
            curve.close()
            NSGradient(starting:rgb(0xbecffa,0.12),ending:rgb(0xffffff,0.30))!.draw(in:curve,angle:340)
            rgb(0xffffff,0.50).setStroke()
            curve.lineWidth = 0.75
            curve.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
    let word = label("Grain",32,.heavy,-1.45,ink)
    let left = (620 - word.size().width - 38) / 2
    word.draw(at:NSPoint(x:left+38, y:(374 - 62 - word.size().height/2).rounded()))
    let mark = NSBezierPath()
    for n in 0...2 {
        let x = left + 9.8 * CGFloat(n)
        mark.move(to:NSPoint(x:x,y:301))
        mark.line(to:NSPoint(x:x+7.3,y:324))
        mark.line(to:NSPoint(x:x+13.9,y:324))
        mark.line(to:NSPoint(x:x+6.6,y:301))
        mark.close()
    }
    NSGradient(starting:rgb(0x587cff),ending:rgb(0x1236f0))!.draw(in:mark,angle:-90)
    let arrow = NSBezierPath()
    arrow.move(to:NSPoint(x:274,y:190))
    arrow.line(to:NSPoint(x:346,y:190))
    arrow.move(to:NSPoint(x:329,y:207))
    arrow.line(to:NSPoint(x:346,y:190))
    arrow.line(to:NSPoint(x:329,y:173))
    arrow.lineJoinStyle = .round
    arrow.lineCapStyle = .round
    arrow.lineWidth = 5.5
    accent.setStroke()
    arrow.stroke()
    center(label("Drag Grain to Applications",17,.semibold,-0.44,rgb(0x243452)),topY:320)
}

for (scale, proof) in [(1,false),(2,false),(2,true)] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width*scale,pixelsHigh:height*scale,
        bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
        bytesPerRow:0,bitsPerPixel:0)!
    bitmap.size = canvas.size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)!
    draw()
    let name = scale == 1 ? "install.png" : "install@2x.png"
    if !proof { try bitmap.representation(using:.png, properties:[:])!.write(to:root.appendingPathComponent(name)) }
    if proof {
        // The proof stays outside the disk image.
        for (x, path, title) in [(148.0,root.appendingPathComponent("Grain.app").path,"Grain"),
                                  (472.0,"/Applications","Applications")] {
            let frame = NSRect(x:x-56,y:190-56,width:112,height:112)
            NSWorkspace.shared.icon(forFile:path).draw(in:frame)
            center(label(title,14,.medium,0,.black),x:x,topY:254)
        }
        try bitmap.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent("layout-proof.png"))
    }
    NSGraphicsContext.restoreGraphicsState()
}
