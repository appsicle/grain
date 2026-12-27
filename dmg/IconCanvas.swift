// Place the rendered mark on the macOS icon grid. Preserve transparency.
import AppKit
let original = NSImage(contentsOfFile:CommandLine.arguments[1])!
let output = URL(fileURLWithPath:CommandLine.arguments[2])
let canvas = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:1024, pixelsHigh:1024,
    bitsPerSample:8, samplesPerPixel:4, hasAlpha:true, isPlanar:false,
    colorSpaceName:.deviceRGB, bytesPerRow:0,bitsPerPixel:0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:canvas)!
NSGraphicsContext.current!.imageInterpolation = .high
NSColor.clear.setFill()
NSRect(x:0,y:0,width:1024,height:1024).fill(using:.copy)
// The source tile spans 1148 by 1142 in its transparent 1254-point square.
original.draw(in:NSRect(x:64,y:70,width:900,height:900),from:.zero,operation:.sourceOver,fraction:1)
NSGraphicsContext.restoreGraphicsState()
try canvas.representation(using:.png,properties:[:])!.write(to:output)
