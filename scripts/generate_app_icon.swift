import AppKit

let size = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let bg = NSRect(x: 0, y: 0, width: size, height: size)
NSGradient(starting: NSColor(calibratedRed: 0.01, green: 0.09, blue: 0.17, alpha: 1),
           ending: NSColor(calibratedRed: 0.00, green: 0.02, blue: 0.07, alpha: 1))!
    .draw(in: bg, angle: -90)

func path(_ points: [(CGFloat,CGFloat)], closed: Bool = true) -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: points[0].0,y: points[0].1))
    for (x,y) in points.dropFirst() { p.line(to: NSPoint(x:x,y:y)) }
    if closed { p.close() }
    return p
}
let cyan = NSColor(calibratedRed: 0.05, green: 0.89, blue: 0.98, alpha: 1)
let shield = path([(512,960),(890,790),(865,440),(750,260),(512,115),(274,260),(159,440),(134,790)])
shield.lineWidth = 28
cyan.setStroke()
shield.stroke()

let road = path([(420,0),(480,265),(544,265),(604,0)])
NSColor(calibratedWhite: 0.85, alpha: 0.6).setFill()
road.fill()
let stripe = path([(493,40),(500,115),(524,115),(531,40)])
NSColor.white.setFill()
stripe.fill()

let car = NSBezierPath(roundedRect: NSRect(x: 206,y: 380,width:612,height:300), xRadius: 135,yRadius: 135)
NSColor(calibratedRed: 0.65, green: 0.79, blue: 0.89, alpha: 1).setFill()
car.fill()
let windshield = path([(295,574),(380,676),(642,676),(730,574)])
NSColor(calibratedRed: 0.03, green: 0.16, blue: 0.27, alpha: 1).setFill()
windshield.fill()
for x in [240.0,690.0] {
    let lamp = NSBezierPath(roundedRect: NSRect(x:x,y:490,width:95,height:29),xRadius:14,yRadius:14)
    NSColor.white.setFill()
    lamp.fill()
}
let camera = NSBezierPath(roundedRect: NSRect(x:230,y:215,width:564,height:290),xRadius:85,yRadius:85)
NSColor(calibratedRed: 0.02, green: 0.13, blue: 0.24, alpha: 1).setFill()
camera.fill()
camera.lineWidth = 17
cyan.setStroke()
camera.stroke()
let lensOuter = NSBezierPath(ovalIn: NSRect(x:382,y:260,width:260,height:220))
NSColor(calibratedRed: 0.37,green:0.72,blue:0.91,alpha:1).setFill()
lensOuter.fill()
let lens = NSBezierPath(ovalIn: NSRect(x:416,y:290,width:192,height:160))
NSColor(calibratedRed: 0.01,green:0.07,blue:0.16,alpha:1).setFill()
lens.fill()
let lensCenter = NSBezierPath(ovalIn: NSRect(x:468,y:332,width:88,height:78))
NSColor(calibratedRed: 0.03,green:0.43,blue:0.69,alpha:1).setFill()
lensCenter.fill()
let rec = NSBezierPath(ovalIn: NSRect(x:687,y:402,width:53,height:53))
NSColor.systemRed.setFill()
rec.fill()
image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data:tiff),
      let png = rep.representation(using:.png,properties:[:]) else { fatalError("PNG export failed") }
let output = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: (output as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
try png.write(to: URL(fileURLWithPath:output))
print("App icon generated: " + output)
