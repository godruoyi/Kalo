#if KALO_DEV
import AppKit
import SwiftUI

@MainActor
enum IconGenerator {
    static func generate(into directoryPath: String) -> Bool {
        let dir = URL(fileURLWithPath: directoryPath, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            fputs("✗ Failed to create iconset directory: \(error.localizedDescription)\n", stderr)
            return false
        }

        let sizes: [(name: String, px: Int)] = [
            ("icon_16x16.png", 16),
            ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32),
            ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128),
            ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256),
            ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512),
            ("icon_512x512@2x.png", 1024),
        ]

        for entry in sizes {
            guard let cg = renderCGImage(pixelSize: entry.px),
                  let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
            else {
                fputs("✗ Failed to render icon: \(entry.name)\n", stderr)
                return false
            }
            let out = dir.appendingPathComponent(entry.name)
            do {
                try data.write(to: out)
            } catch {
                fputs("✗ Failed to write icon: \(error.localizedDescription)\n", stderr)
                return false
            }
        }
        return true
    }

    private static func renderCGImage(pixelSize: Int) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let cgCtx = CGContext(
                  data: nil,
                  width: pixelSize,
                  height: pixelSize,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        let ctx = NSGraphicsContext(cgContext: cgCtx, flipped: false)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx

        let s = CGFloat(pixelSize)
        let pad = s * 0.09
        let box = NSRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
        let radius = box.width * 0.225

        // Soft drop shadow
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.02)
        shadow.shadowBlurRadius = s * 0.045
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
        shadow.set()

        // Base white calendar card
        let cardPath = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
        let bgGrad = NSGradient(
            starting: NSColor(calibratedRed: 0.99, green: 0.99, blue: 1.0, alpha: 1.0),
            ending: NSColor(calibratedRed: 0.93, green: 0.94, blue: 0.96, alpha: 1.0)
        )
        bgGrad?.draw(in: cardPath, angle: -90)

        // Reset shadow for inner artwork
        NSShadow().set()

        // Clip to squircle card
        ctx.cgContext.saveGState()
        cardPath.addClip()

        // Red-coral top calendar banner
        let headerH = box.height * 0.30
        let headerRect = NSRect(x: box.minX, y: box.maxY - headerH, width: box.width, height: headerH)
        let headerGrad = NSGradient(
            starting: NSColor(calibratedRed: 0.96, green: 0.30, blue: 0.27, alpha: 1.0),
            ending: NSColor(calibratedRed: 0.85, green: 0.19, blue: 0.20, alpha: 1.0)
        )
        headerGrad?.draw(in: headerRect, angle: -90)

        // Calendar binding rings
        let ringW = box.width * 0.065
        let ringH = box.height * 0.11
        let ringY = box.maxY - headerH * 0.62
        for xRatio in [0.28, 0.72] as [CGFloat] {
            let rx = box.minX + box.width * xRatio - ringW / 2
            let ringPath = NSBezierPath(
                roundedRect: NSRect(x: rx, y: ringY, width: ringW, height: ringH),
                xRadius: ringW / 2,
                yRadius: ringW / 2
            )
            NSColor.white.withAlphaComponent(0.92).setFill()
            ringPath.fill()
        }

        // Bold crisp "31" / clock-calendar center glyph
        let bodyRect = NSRect(x: box.minX, y: box.minY, width: box.width, height: box.height - headerH)
        let dayText = "22" as NSString
        let font = NSFont.systemFont(ofSize: bodyRect.height * 0.64, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(calibratedRed: 0.13, green: 0.15, blue: 0.20, alpha: 1.0),
        ]
        let tSize = dayText.size(withAttributes: attrs)
        let tOrigin = NSPoint(
            x: bodyRect.midX - tSize.width / 2,
            y: bodyRect.midY - tSize.height / 2 + bodyRect.height * 0.03
        )
        dayText.draw(at: tOrigin, withAttributes: attrs)

        // Subtle accent event dots at bottom
        let dotR = box.width * 0.034
        let dotY = bodyRect.minY + bodyRect.height * 0.14
        let dotColors: [NSColor] = [
            NSColor(calibratedRed: 0.18, green: 0.50, blue: 0.98, alpha: 1.0),
            NSColor(calibratedRed: 0.20, green: 0.76, blue: 0.44, alpha: 1.0),
            NSColor(calibratedRed: 0.98, green: 0.58, blue: 0.15, alpha: 1.0),
        ]
        let spacing = dotR * 3.0
        for (idx, color) in dotColors.enumerated() {
            let offset = CGFloat(idx - 1) * spacing
            let dRect = NSRect(x: bodyRect.midX + offset - dotR, y: dotY - dotR, width: dotR * 2, height: dotR * 2)
            color.setFill()
            NSBezierPath(ovalIn: dRect).fill()
        }

        ctx.cgContext.restoreGState()

        // Crisp subtle border
        NSColor.black.withAlphaComponent(0.08).setStroke()
        cardPath.lineWidth = max(1, s * 0.008)
        cardPath.stroke()

        NSGraphicsContext.restoreGraphicsState()
        return cgCtx.makeImage()
    }
}
#endif
