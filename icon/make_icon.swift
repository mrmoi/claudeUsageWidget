import AppKit

// Draws the UsageWidget app icon: warm gradient squircle with a usage gauge.
let S: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: S, height: S)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// macOS icon grid: 824pt squircle centered in 1024 canvas
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let path = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.3).cgColor)
NSColor.black.setFill(); path.fill()
ctx.restoreGState()

path.addClip()
let grad = NSGradient(colors: [NSColor(red: 0.93, green: 0.55, blue: 0.38, alpha: 1),
                               NSColor(red: 0.78, green: 0.33, blue: 0.20, alpha: 1)])!
grad.draw(in: body, angle: -90)

// Gauge: 270° arc, track + filled portion
let c = CGPoint(x: 512, y: 500), r: CGFloat = 250
func arc(from a: CGFloat, to b: CGFloat, color: NSColor, width: CGFloat) {
  let p = NSBezierPath()
  p.appendArc(withCenter: c, radius: r, startAngle: a, endAngle: b, clockwise: true)
  p.lineWidth = width; p.lineCapStyle = .round
  color.setStroke(); p.stroke()
}
arc(from: 225, to: -45, color: NSColor.white.withAlphaComponent(0.28), width: 78)
arc(from: 225, to: 20, color: .white, width: 78)   // ~70% filled

// Needle dot at end of fill
let ang = 20 * CGFloat.pi / 180
let tip = CGPoint(x: c.x + r * cos(ang), y: c.y + r * sin(ang))
NSColor(red: 0.78, green: 0.33, blue: 0.20, alpha: 1).setFill()
NSBezierPath(ovalIn: CGRect(x: tip.x - 20, y: tip.y - 20, width: 40, height: 40)).fill()

// Three small bars at the gauge's base
let barW: CGFloat = 52, gap: CGFloat = 30
let hs: [CGFloat] = [70, 110, 150]
let x0 = c.x - (3 * barW + 2 * gap) / 2
for (i, h) in hs.enumerated() {
  let rect = CGRect(x: x0 + CGFloat(i) * (barW + gap), y: 395, width: barW, height: h)
  NSColor.white.setFill()
  NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14).fill()
}
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
