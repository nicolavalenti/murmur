import SwiftUI

private let offWhite = Color(red: 0.94, green: 0.94, blue: 0.94)
private let pillBlack = Color(red: 0.04, green: 0.04, blue: 0.04)
private let warningRed = Color(red: 1.0, green: 0.27, blue: 0.27)
private let warningThreshold = 570  // 9 min 30 sec — matches 600s backend limit

private let pillWidth: CGFloat = 124
private let pillHeight: CGFloat = 26
/// Messages widen the pill up to this, inside the 220pt window.
private let maxMessageWidth: CGFloat = 208
private let messageFont = NSFont.systemFont(ofSize: 10.5, weight: .medium)

struct PillView: View {
    @EnvironmentObject var controller: PillController

    @State private var pillScale: CGFloat = 0.4
    @State private var pillOpacity: Double = 0.0

    var body: some View {
        ZStack {
            Color.clear

            RoundedRectangle(cornerRadius: pillHeight / 2)
                .fill(pillBlack)
                .frame(width: currentWidth, height: pillHeight)
                .shadow(color: .black.opacity(0.5), radius: 9, x: 0, y: 4)
                .overlay {
                    content
                        .padding(.horizontal, 8)
                        .frame(width: currentWidth, height: pillHeight)
                }
                .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.2), value: currentWidth)
                .scaleEffect(pillScale)
                .opacity(pillOpacity)
        }
        .onAppear {
            // If the window is created while already in .recording state (first use),
            // onChange won't fire — trigger the animation manually here.
            if case .recording = controller.state {
                pillScale = 0.4
                pillOpacity = 0.0
                withAnimation(.spring(response: 0.28, dampingFraction: 0.6)) {
                    pillScale = 1.0
                    pillOpacity = 1.0
                }
            }
        }
        .onChange(of: controller.state) { newState in
            switch newState {
            case .recording:
                // Reset to small/invisible before animating in
                pillScale = 0.4
                pillOpacity = 0.0
                withAnimation(.spring(response: 0.28, dampingFraction: 0.6)) {
                    pillScale = 1.0
                    pillOpacity = 1.0
                }
            case .done:
                // Zoom out while still showing the three dots
                withAnimation(.easeIn(duration: 0.18)) {
                    pillScale = 0.4
                    pillOpacity = 0.0
                }
            case .error:
                // A message can follow .done ("Pasted without polish"), when
                // the pill has already zoomed out. Bring it back to read.
                if pillOpacity < 1 {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        pillScale = 1.0
                        pillOpacity = 1.0
                    }
                }
            default:
                break
            }
        }
    }

    /// Wide enough for the message, never narrower than the recording pill.
    private var currentWidth: CGFloat {
        guard case .error(let msg, let lost) = controller.state else { return pillWidth }
        let text = (msg as NSString).size(withAttributes: [.font: messageFont]).width
        let dot: CGFloat = lost ? 11 : 0
        return min(maxMessageWidth, max(pillWidth, ceil(text) + dot + 28))
    }

    private var stateKey: Int {
        switch controller.state {
        case .hidden: return 0
        case .recording: return 1
        case .processing: return 2
        case .done: return 3
        case .error: return 4
        }
    }

    @ViewBuilder private var content: some View {
        switch controller.state {
        case .hidden:
            EmptyView()
        case .recording(let since):
            RecordingContent(since: since)
        case .processing:
            ProcessingContent()
        case .done:
            ProcessingContent()
        case .error(let msg, let lost):
            HStack(spacing: 6) {
                if lost {
                    // Red marks an urgent state (DESIGN.md → Colour): this
                    // dictation did not reach the app.
                    Circle()
                        .fill(warningRed)
                        .frame(width: 5, height: 5)
                }
                Text(msg)
                    .font(Font(messageFont))
                    .foregroundColor(offWhite)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
    }
}

private struct RecordingContent: View {
    let since: Date
    @EnvironmentObject var controller: PillController
    @State private var pulse = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(since)))
            let isWarning = elapsed >= warningThreshold
            let tintColor = isWarning ? warningRed : offWhite
            HStack(spacing: 6) {
                Circle()
                    .fill(tintColor)
                    .frame(width: 5, height: 5)
                    .opacity(pulse ? 0.45 : 1.0)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)

                Waveform(level: controller.level)
                    .frame(maxWidth: .infinity)

                Text(String(format: "%d:%02d", elapsed / 60, elapsed % 60))
                    .font(.system(size: 10, weight: .regular, design: .default))
                    .monospacedDigit()
                    .foregroundColor(tintColor)
            }
        }
        .onAppear { pulse = true }
    }
}

private struct ProcessingContent: View {
    @State private var animate = false
    private let dotCount = 3

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<dotCount, id: \.self) { i in
                Circle()
                    .fill(offWhite)
                    .frame(width: 5, height: 5)
                    .opacity(animate ? 0.25 : 1.0)
                    .animation(
                        .easeInOut(duration: 0.6)
                            .repeatForever(autoreverses: true)
                            .delay(Double(i) * 0.18),
                        value: animate
                    )
            }
        }
        .onAppear { animate = true }
    }
}
