import SwiftUI
import AppKit

/// Design tokens from DESIGN.md → Colour. One place, so views never hardcode hex.
enum Brand {
    static let ink      = Color(red: 0.04, green: 0.04, blue: 0.04)          // #0A0A0A
    static let graphite = Color(red: 0x2A / 255, green: 0x2A / 255, blue: 0x2C / 255) // #2A2A2C
    static let paper    = Color(red: 0.94, green: 0.94, blue: 0.94)          // #F0F0F0
    static let red      = Color(red: 1.0, green: 0.27, blue: 0.27)           // #FF4545
    static let nsRed    = NSColor(srgbRed: 1.0, green: 0.27, blue: 0.27, alpha: 1)
    /// Secondary text. System .secondary measured 3.8:1 on tinted cards in
    /// light mode; this holds 5:1 or better in both appearances.
    static let muted    = Color.primary.opacity(0.78)
}

/// One part of one quote mark, drawn in the app icon's 1024 grid and mapped
/// onto the icon body (824pt square at 100,100). Same geometry as
/// icon/make-icons.swift, so the in-app mark always matches the Dock icon.
/// Head and tail are separate shapes: filled as one path they can cancel out
/// where they overlap.
private struct QuotePart: Shape {
    enum Part { case head, tail }
    let cx: CGFloat
    let part: Part
    private let cy: CGFloat = 440
    private let r: CGFloat = 96

    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x - 100) / 824 * rect.width,
                    y: rect.minY + (y - 100) / 824 * rect.height)
        }
        var path = Path()
        switch part {
        case .head:
            let tl = p(cx - r, cy - r), br = p(cx + r, cy + r)
            path.addEllipse(in: CGRect(x: tl.x, y: tl.y, width: br.x - tl.x, height: br.y - tl.y))
        case .tail:
            path.move(to: p(cx + r, cy))
            path.addCurve(to: p(cx - 0.55 * r, cy + 2.6 * r),
                          control1: p(cx + r * 1.04, cy + 1.45 * r),
                          control2: p(cx + 0.4 * r, cy + 2.3 * r))
            path.addCurve(to: p(cx, cy + r),
                          control1: p(cx - 0.15 * r, cy + 2.05 * r),
                          control2: p(cx + 0.1 * r, cy + 1.6 * r))
            path.closeSubpath()
        }
        return path
    }
}

/// The Murmur mark: two quote marks on an Ink tile, as in the app icon.
struct QuotedMark: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.2245, style: .continuous)
                .fill(LinearGradient(colors: [Brand.graphite, Brand.ink], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: size * 0.2245, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: max(0.5, size / 275))
            QuotePart(cx: 390, part: .head).fill(Brand.paper)
            QuotePart(cx: 390, part: .tail).fill(Brand.paper)
            QuotePart(cx: 634, part: .head).fill(Brand.red)
            QuotePart(cx: 634, part: .tail).fill(Brand.red)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Murmur")
    }
}

/// Native sidebar material, so the sidebar reads as macOS chrome.
struct SidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .sidebar
        v.blendingMode = .behindWindow
        v.state = .followsWindowActiveState
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
