// Renders the Murmur "Quoted" mark from code, so the icon is reproducible.
// Spec lives in DESIGN.md. Run from mac/:  swift icon/make-icons.swift
//
// Outputs:
//   icon/AppIcon.iconset/*.png   (all macOS icon sizes)
//   murmur_menubar.png / @2x     (18pt template glyph for the status bar)
// Then:  iconutil -c icns icon/AppIcon.iconset -o AppIcon.icns

import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Tokens (DESIGN.md → Colour)
let ink      = CGColor(srgbRed: 0.04, green: 0.04, blue: 0.04, alpha: 1)   // #0A0A0A
let graphite = CGColor(srgbRed: 0x2A/255, green: 0x2A/255, blue: 0x2C/255, alpha: 1) // #2A2A2C
let paper    = CGColor(srgbRed: 0.94, green: 0.94, blue: 0.94, alpha: 1)   // #F0F0F0
let red      = CGColor(srgbRed: 1.0, green: 0.27, blue: 0.27, alpha: 1)    // #FF4545

/// One quote mark: a dot with a tail curling down and left. Returned as two
/// separate paths (head, tail) because filling them as one path can punch a
/// hole where they overlap, depending on winding direction.
func quoteMark(cx: CGFloat, cy: CGFloat, r: CGFloat) -> [CGPath] {
    let head = CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r), transform: nil)
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: cx + r, y: cy))
    tail.addCurve(to: CGPoint(x: cx - 0.55 * r, y: cy + 2.6 * r),
                  control1: CGPoint(x: cx + r * 1.04, y: cy + 1.45 * r),
                  control2: CGPoint(x: cx + 0.4 * r, y: cy + 2.3 * r))
    tail.addCurve(to: CGPoint(x: cx, y: cy + r),
                  control1: CGPoint(x: cx - 0.15 * r, y: cy + 2.05 * r),
                  control2: CGPoint(x: cx + 0.1 * r, y: cy + 1.6 * r))
    tail.closeSubpath()
    return [head, tail]
}

func fill(_ ctx: CGContext, _ paths: [CGPath], _ color: CGColor) {
    ctx.setFillColor(color)
    for p in paths { ctx.addPath(p); ctx.fillPath() }
}

func makeContext(_ px: Int) -> CGContext {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    return ctx
}

func writePNG(_ ctx: CGContext, to path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
}

/// App icon on Apple's 1024 grid: 824pt body, 185pt corner radius.
/// Drawn in SVG-style coordinates (y down) so numbers match DESIGN.md.
func drawIcon(px: Int) -> CGContext {
    let ctx = makeContext(px)
    let s = CGFloat(px) / 1024
    ctx.translateBy(x: 0, y: CGFloat(px))
    ctx.scaleBy(x: s, y: -s)

    let bodyRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let body = CGPath(roundedRect: bodyRect, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Soft drop shadow under the body (offset is in device space, y up).
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 28 * s,
                  color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.30))
    ctx.addPath(body); ctx.setFillColor(ink); ctx.fillPath()
    ctx.restoreGState()

    // Body: graphite → ink, top to bottom.
    ctx.saveGState()
    ctx.addPath(body); ctx.clip()
    let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                          colors: [graphite, ink] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [])
    ctx.restoreGState()

    // Hairline rim, 8% white.
    if px >= 64 {
        let rim = CGPath(roundedRect: bodyRect.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 184, cornerHeight: 184, transform: nil)
        ctx.addPath(rim)
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.08))
        ctx.setLineWidth(3)
        ctx.strokePath()
    }

    // The mark: paper quote (what you said) + red quote (live).
    fill(ctx, quoteMark(cx: 390, cy: 440, r: 96), paper)
    fill(ctx, quoteMark(cx: 634, cy: 440, r: 96), red)
    return ctx
}

/// Menu bar glyph on an 18pt grid. Template image: only alpha matters,
/// macOS tints it for light/dark menu bars.
func drawGlyph(scale: Int) -> CGContext {
    let px = 18 * scale
    let ctx = makeContext(px)
    let s = CGFloat(scale)
    ctx.translateBy(x: 0, y: CGFloat(px))
    ctx.scaleBy(x: s, y: -s)
    let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
    fill(ctx, quoteMark(cx: 5.5, cy: 6.6, r: 2.4), black)
    fill(ctx, quoteMark(cx: 11.7, cy: 6.6, r: 2.4), black)
    return ctx
}

let fm = FileManager.default
let iconset = "icon/AppIcon.iconset"
try? fm.removeItem(atPath: iconset)
try! fm.createDirectory(atPath: iconset, withIntermediateDirectories: true)

for base in [16, 32, 128, 256, 512] {
    writePNG(drawIcon(px: base), to: "\(iconset)/icon_\(base)x\(base).png")
    writePNG(drawIcon(px: base * 2), to: "\(iconset)/icon_\(base)x\(base)@2x.png")
}
writePNG(drawGlyph(scale: 1), to: "murmur_menubar.png")
writePNG(drawGlyph(scale: 2), to: "murmur_menubar@2x.png")
writePNG(drawIcon(px: 1024), to: "icon/murmur-icon-1024.png")
print("icons written")
