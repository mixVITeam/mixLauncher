// The app icon, drawn in code so the repository holds no image files.
// launcher.sh turns it into an .icns unless a custom launcher.icns exists.
import AppKit
import SwiftUI

@MainActor
enum Icon {
    static func image(size: CGFloat = 1024) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        defer { NSGraphicsContext.restoreGraphicsState() }

        // The same icon mixVI.app gets from run-game-mode.sh: "VI" on a dark
        // rounded square, so the launcher and the game look like one app.
        let rect = NSRect(x: 0, y: 0, width: size, height: size)
        let pad = size * 0.08
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: pad, dy: pad), xRadius: size * 0.22, yRadius: size * 0.22)
        NSGradient(colors: [
            NSColor(calibratedRed: 0.14, green: 0.10, blue: 0.24, alpha: 1.0),
            NSColor(calibratedRed: 0.06, green: 0.05, blue: 0.11, alpha: 1.0),
        ])?.draw(in: path, angle: -90)
        NSColor(calibratedRed: 0.96, green: 0.48, blue: 0.72, alpha: 0.55).setStroke()
        path.lineWidth = max(1.0, size * 0.02)
        path.stroke()

        let title = "VI" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size * 0.44, weight: .black),
            .foregroundColor: NSColor(calibratedRed: 0.98, green: 0.72, blue: 0.86, alpha: 1.0),
        ]
        let textSize = title.size(withAttributes: attrs)
        title.draw(at: NSPoint(x: (size - textSize.width) / 2, y: (size - textSize.height) / 2), withAttributes: attrs)
        return rep
    }

    /// Only the "VI", on a transparent square: the foreground layer of the
    /// Icon Composer icon, whose background launcher.sh fills itself.
    static func layer(size: CGFloat = 1024) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        defer { NSGraphicsContext.restoreGraphicsState() }
        // 0.52 of the layer is the 0.44 of the .icns, whose tile is 0.84 of its canvas.
        let title = "VI" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size * 0.52, weight: .black),
            .foregroundColor: NSColor(calibratedRed: 0.98, green: 0.72, blue: 0.86, alpha: 1.0),
        ]
        let textSize = title.size(withAttributes: attrs)
        title.draw(at: NSPoint(x: (size - textSize.width) / 2, y: (size - textSize.height) / 2), withAttributes: attrs)
        return rep
    }

    static func writeLayer(to path: String) -> Bool {
        guard let data = layer()?.representation(using: .png, properties: [:]) else { return false }
        return FileManager.default.createFile(atPath: path, contents: data)
    }

    static func write(to path: String) -> Bool {
        guard let data = image()?.representation(using: .png, properties: [:]) else { return false }
        return FileManager.default.createFile(atPath: path, contents: data)
    }
}
