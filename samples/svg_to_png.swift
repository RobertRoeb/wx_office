// Draws SVG files as PNG: swiftc svg_to_png.swift -o X && X WIDTH FILE.svg ...
// Writes FILE.png next to each (macOS; used by make_samples.py).
import AppKit

for path in CommandLine.arguments.dropFirst(2) {
    let url = URL(fileURLWithPath: path)
    guard let image = NSImage(contentsOf: url), let width = Int(CommandLine.arguments[1]) else { fatalError(path) }
    let height = Int((Double(width) * image.size.height / image.size.width).rounded())
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: url.deletingPathExtension().appendingPathExtension("png"))
}
