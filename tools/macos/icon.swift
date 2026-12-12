import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])

func polygon(_ points: [CGPoint], color: NSColor) {
    let path = NSBezierPath()
    path.move(to: points[0])
    for point in points.dropFirst() { path.line(to: point) }
    path.close()
    color.setFill()
    path.fill()
}

func drawIcon() {
    let plate = NSBezierPath(roundedRect: NSRect(x: 66, y: 66, width: 892, height: 892), xRadius: 210, yRadius: 210)
    NSGradient(starting: NSColor(srgbRed: 0.29, green: 0.38, blue: 0.33, alpha: 1),
               ending: NSColor(srgbRed: 0.12, green: 0.18, blue: 0.16, alpha: 1))!.draw(in: plate, angle: -55)

    let ground = NSBezierPath(roundedRect: NSRect(x: 216, y: 242, width: 592, height: 33), xRadius: 16, yRadius: 16)
    NSColor(srgbRed: 0.54, green: 0.64, blue: 0.53, alpha: 1).setFill()
    ground.fill()

    let cream = NSColor(srgbRed: 0.96, green: 0.92, blue: 0.82, alpha: 1)
    polygon([CGPoint(x: 290, y: 300), CGPoint(x: 290, y: 548), CGPoint(x: 512, y: 734),
             CGPoint(x: 734, y: 548), CGPoint(x: 734, y: 300)], color: cream)
    let door = NSBezierPath(roundedRect: NSRect(x: 459, y: 287, width: 106, height: 178), xRadius: 11, yRadius: 11)
    NSColor(srgbRed: 0.17, green: 0.25, blue: 0.21, alpha: 1).setFill()
    door.fill()

    let roof = NSBezierPath()
    roof.move(to: NSPoint(x: 222, y: 534))
    roof.line(to: NSPoint(x: 512, y: 777))
    roof.line(to: NSPoint(x: 802, y: 534))
    roof.lineWidth = 43
    roof.lineCapStyle = .round
    roof.lineJoinStyle = .round
    cream.setStroke()
    roof.stroke()
}

let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 512, pixelsHigh: 512,
                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
let transform = NSAffineTransform()
transform.scale(by: 0.5)
transform.concat()
drawIcon()
NSGraphicsContext.restoreGraphicsState()
try image.representation(using: .png, properties: [:])!.write(to: output)
