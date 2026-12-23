// Draws the app icon: an A whose crossbar is the line for the current time. As in the day view, it runs to the right edge.
// The line stays red in every version: with a blue one, the icon looks like the App Store's.
// Usage: xcrun swift scripts/draw-icon.swift   (writes Resources/Assets.xcassets/AppIcon.appiconset and Resources/AppIcon.icns)
import AppKit

struct Look { let ground: NSColor?, letter: NSColor, line: NSColor }
func color(_ r: Double, _ g: Double, _ b: Double) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

let light = Look(ground: color(0.98, 0.965, 0.94), letter: color(0.13, 0.13, 0.14), line: color(0.66, 0.23, 0.11))
let dark = Look(ground: color(0.09, 0.13, 0.20), letter: color(0.98, 0.965, 0.94), line: color(0.93, 0.42, 0.27))
// The system colors this one itself, so it only has brightness.
let tinted = Look(ground: .black, letter: color(0.62, 0.62, 0.62), line: .white)

/// `mac` leaves the empty edge that Mac icons have, with rounded corners. iOS rounds a full square itself.
func draw(_ look: Look, pixels: Int, mac: Bool = false) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let context = NSGraphicsContext.current!.cgContext
    let side = Double(pixels)
    // A board of 100 x 100 with the origin at the top left.
    context.translateBy(x: 0, y: side); context.scaleBy(x: side / 100, y: -side / 100)
    if mac {
        let edge = 100 * 100.0 / 1024
        context.translateBy(x: edge, y: edge); context.scaleBy(x: 0.8046875, y: 0.8046875)
        context.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerWidth: 22.5, cornerHeight: 22.5, transform: nil)); context.clip()
    }
    if let ground = look.ground { context.setFillColor(ground.cgColor); context.fill(CGRect(x: 0, y: 0, width: 100, height: 100)) }
    context.setLineCap(.round); context.setLineJoin(.round)
    context.setStrokeColor(look.letter.cgColor); context.setLineWidth(8)
    context.addLines(between: [CGPoint(x: 24, y: 79), CGPoint(x: 50, y: 21), CGPoint(x: 76, y: 79)]); context.strokePath()
    context.setStrokeColor(look.line.cgColor); context.setLineWidth(5)
    context.addLines(between: [CGPoint(x: 16, y: 58), CGPoint(x: 110, y: 58)]); context.strokePath()
    context.setFillColor(look.line.cgColor); context.fillEllipse(in: CGRect(x: 9.5, y: 51.5, width: 13, height: 13))
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

let files = FileManager.default
let set = URL(fileURLWithPath: "Resources/Assets.xcassets/AppIcon.appiconset")
try files.createDirectory(at: set, withIntermediateDirectories: true)
try draw(light, pixels: 1024).write(to: set.appending(path: "light.png"))
try draw(dark, pixels: 1024).write(to: set.appending(path: "dark.png"))
try draw(tinted, pixels: 1024).write(to: set.appending(path: "tinted.png"))

// The Mac always gets the dark look: macOS darkens a light background by itself in dark mode, but not the dark letter on it.
let iconset = files.temporaryDirectory.appending(path: "AppIcon.iconset")
try? files.removeItem(at: iconset)
try files.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try draw(dark, pixels: size, mac: true).write(to: iconset.appending(path: "icon_\(size)x\(size).png"))
    try draw(dark, pixels: size * 2, mac: true).write(to: iconset.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let pack = Process()
pack.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
pack.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try pack.run(); pack.waitUntilExit()
exit(pack.terminationStatus)
