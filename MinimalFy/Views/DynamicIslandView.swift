import AppKit
import SwiftUI

enum DynamicIslandMetrics {
    static let compactWidth: CGFloat = 380
    static let expandedWidth: CGFloat = 700
    static let hoverWidth: CGFloat = 760
    static let height: CGFloat = 38
    static let hoverHeight: CGFloat = 64
    static let cornerRadius: CGFloat = 13
    static let expandedLeftWidth: CGFloat = 200
    static let notchClearance: CGFloat = 280
    static let expandedRightWidth: CGFloat = 192
    static let timelineWidth: CGFloat = 170
    static let compactLeftWidth: CGFloat = 160
    static let compactNotchClearance: CGFloat = 128
    static let compactRightWidth: CGFloat = 68
    static let hoverHorizontalTolerance: CGFloat = 3
    static let hoverBottomTolerance: CGFloat = 7
}

struct DynamicIslandView: View {
    @ObservedObject var viewModel: PlaybackViewModel

    private var islandWidth: CGFloat {
        viewModel.isExpanded ? DynamicIslandMetrics.expandedWidth : DynamicIslandMetrics.compactWidth
    }

    var body: some View {
        ZStack(alignment: .top) {
            island
                .frame(width: islandWidth, height: DynamicIslandMetrics.height)
                .contentShape(NotchIslandShape(bottomRadius: DynamicIslandMetrics.cornerRadius))

            HoverTrackingView(
                islandWidth: islandWidth,
                islandHeight: DynamicIslandMetrics.height,
                horizontalTolerance: DynamicIslandMetrics.hoverHorizontalTolerance,
                bottomTolerance: DynamicIslandMetrics.hoverBottomTolerance
            ) { hovering in
                viewModel.setHovering(hovering)
            }
            .frame(width: DynamicIslandMetrics.hoverWidth, height: DynamicIslandMetrics.hoverHeight)
        }
        .frame(width: DynamicIslandMetrics.hoverWidth, height: DynamicIslandMetrics.hoverHeight, alignment: .top)
    }

    private var island: some View {
        ZStack {
            islandBackground

            content
                .padding(.horizontal, viewModel.isExpanded ? 14 : 12)
                .frame(width: islandWidth, height: DynamicIslandMetrics.height)
        }
        .scaleEffect(viewModel.isExpanded ? 1.01 : 1)
        .animation(.interpolatingSpring(stiffness: 240, damping: 19), value: viewModel.isExpanded)
        .animation(.easeInOut(duration: 0.14), value: viewModel.status)
    }

    private var islandBackground: some View {
        NotchIslandShape(bottomRadius: DynamicIslandMetrics.cornerRadius)
            .fill(.ultraThinMaterial)
            .overlay(
                NotchIslandShape(bottomRadius: DynamicIslandMetrics.cornerRadius)
                    .fill(Color.black.opacity(0.93))
            )
            .overlay(
                NotchIslandShape(bottomRadius: DynamicIslandMetrics.cornerRadius)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }

    @ViewBuilder
    private var content: some View {
        if let playback = viewModel.playback {
            if viewModel.isExpanded {
                expandedPlaybackContent(playback)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                compactPlaybackContent(playback)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        } else {
            emptyStateContent
        }
    }

    private func compactPlaybackContent(_ playback: PlaybackSnapshot) -> some View {
        HStack(spacing: 0) {
            trackText(playback, titleSize: 10.5, subtitleSize: 8.5)
                .frame(width: DynamicIslandMetrics.compactLeftWidth, alignment: .leading)

            Spacer(minLength: 0)
                .frame(width: DynamicIslandMetrics.compactNotchClearance)

            EqualizerBars(isAnimating: playback.isPlaying)
                .frame(width: DynamicIslandMetrics.compactRightWidth, alignment: .trailing)
        }
    }

    private func expandedPlaybackContent(_ playback: PlaybackSnapshot) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                trackText(playback, titleSize: 11, subtitleSize: 9)
                    .frame(width: DynamicIslandMetrics.expandedLeftWidth, alignment: .leading)

                timeline(playback)
                    .frame(width: DynamicIslandMetrics.timelineWidth)
            }
            .frame(width: DynamicIslandMetrics.expandedLeftWidth, alignment: .leading)

            Spacer(minLength: 0)
                .frame(width: DynamicIslandMetrics.notchClearance)

            playbackControls(playback)
            .frame(width: DynamicIslandMetrics.expandedRightWidth, alignment: .trailing)
        }
    }

    private var emptyStateContent: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(emptyStateTitle)
                    .font(.system(size: viewModel.isExpanded ? 11 : 10.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(emptyStateSubtitle)
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            emptyStateAction
        }
    }

    private func trackText(_ playback: PlaybackSnapshot, titleSize: CGFloat, subtitleSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(playback.title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)

            Text(playback.subtitle)
                .font(.system(size: subtitleSize, weight: .medium))
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func timeline(_ playback: PlaybackSnapshot) -> some View {
        if playback.durationMs > 0 {
            GeometryReader { proxy in
                let progress = min(max(CGFloat(playback.progressMs) / CGFloat(playback.durationMs), 0), 1)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.16))

                    Capsule()
                        .fill(Color.white.opacity(0.78))
                        .frame(width: proxy.size.width * progress)
                }
            }
            .frame(height: 4)
        } else {
            Capsule()
                .fill(Color.white.opacity(0.13))
                .frame(height: 4)
        }
    }

    private func playbackControls(_ playback: PlaybackSnapshot) -> some View {
        HStack(spacing: 6) {
            controlButton(systemName: "backward.fill", label: "Previous", size: 25) {
                Task { await viewModel.previous() }
            }

            controlButton(
                systemName: playback.isPlaying ? "pause.fill" : "play.fill",
                label: playback.isPlaying ? "Pause" : "Play",
                size: 29
            ) {
                Task { await viewModel.togglePlayPause() }
            }

            controlButton(systemName: "forward.fill", label: "Next", size: 25) {
                Task { await viewModel.next() }
            }
        }
    }

    @ViewBuilder
    private var emptyStateAction: some View {
        switch viewModel.status {
        case .notConnected:
            Button {
                Task { await viewModel.connect() }
            } label: {
                Text("Connect")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isBusy)
            .help("Connect Spotify")

        case .connecting, .refreshingToken, .loading:
            ProgressView()
                .controlSize(.small)
                .tint(.white)

        default:
            Button {
                Task { await viewModel.refreshPlayback() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .stroke(Color.white.opacity(0.12), lineWidth: 0.75)
                            )
                    )
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isBusy)
            .help("Refresh")
        }
    }

    private var emptyStateTitle: String {
        switch viewModel.status {
        case .notConnected:
            return "MinimalFy"
        case .nothingPlaying:
            return "Nothing playing"
        default:
            return viewModel.status.message
        }
    }

    private var emptyStateSubtitle: String {
        switch viewModel.status {
        case .notConnected:
            return "Spotify Connect"
        case .connecting:
            return "Browser login"
        case .refreshingToken:
            return "Refreshing"
        case .loading:
            return "Checking playback"
        case .noActiveDevice:
            return "Start playback"
        case .premiumRequired:
            return "Premium required"
        case .rateLimited:
            return "Try again soon"
        case .networkError:
            return "Spotify error"
        case .nothingPlaying:
            return "Use Spotify, then refresh"
        case .connected:
            return "Spotify"
        }
    }

    private func controlButton(systemName: String, label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size > 27 ? 12.5 : 10.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white.opacity(0.13))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(Color.white.opacity(0.14), lineWidth: 0.75)
                        )
                )
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isBusy)
        .opacity(viewModel.isBusy ? 0.55 : 1)
        .help(label)
    }

    private func format(milliseconds: Int) -> String {
        let totalSeconds = max(0, milliseconds / 1000)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

private struct HoverTrackingView: NSViewRepresentable {
    let islandWidth: CGFloat
    let islandHeight: CGFloat
    let horizontalTolerance: CGFloat
    let bottomTolerance: CGFloat
    let onHover: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.configure(
            islandWidth: islandWidth,
            islandHeight: islandHeight,
            horizontalTolerance: horizontalTolerance,
            bottomTolerance: bottomTolerance,
            onHover: onHover
        )
        return view
    }

    func updateNSView(_ nsView: TrackingView, context: Context) {
        nsView.configure(
            islandWidth: islandWidth,
            islandHeight: islandHeight,
            horizontalTolerance: horizontalTolerance,
            bottomTolerance: bottomTolerance,
            onHover: onHover
        )
        nsView.evaluateCurrentMouseLocation()
    }

    final class TrackingView: NSView {
        private var islandWidth: CGFloat = 0
        private var islandHeight: CGFloat = 0
        private var horizontalTolerance: CGFloat = 0
        private var bottomTolerance: CGFloat = 0
        private var onHover: ((Bool) -> Void)?
        private var isHovering = false
        private var trackingArea: NSTrackingArea?

        func configure(
            islandWidth: CGFloat,
            islandHeight: CGFloat,
            horizontalTolerance: CGFloat,
            bottomTolerance: CGFloat,
            onHover: @escaping (Bool) -> Void
        ) {
            self.islandWidth = islandWidth
            self.islandHeight = islandHeight
            self.horizontalTolerance = horizontalTolerance
            self.bottomTolerance = bottomTolerance
            self.onHover = onHover
        }

        override func updateTrackingAreas() {
            if let trackingArea {
                removeTrackingArea(trackingArea)
            }

            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
            super.updateTrackingAreas()
        }

        override func mouseEntered(with event: NSEvent) {
            evaluate(event: event)
        }

        override func mouseMoved(with event: NSEvent) {
            evaluate(event: event)
        }

        override func mouseExited(with event: NSEvent) {
            setHovering(false)
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        func evaluateCurrentMouseLocation() {
            guard let window else { return }
            let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
            setHovering(bounds.contains(point) && hoverRect.contains(point))
        }

        private func evaluate(event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            setHovering(hoverRect.contains(point))
        }

        private func setHovering(_ hovering: Bool) {
            guard hovering != isHovering else { return }
            isHovering = hovering
            onHover?(hovering)
        }

        private var hoverRect: NSRect {
            let width = min(bounds.width, islandWidth + horizontalTolerance * 2)
            let height = min(bounds.height, islandHeight + bottomTolerance)
            let x = bounds.midX - width / 2
            let y = bounds.maxY - islandHeight - bottomTolerance
            return NSRect(x: x, y: y, width: width, height: height)
        }
    }
}

private struct NotchIslandShape: Shape {
    let bottomRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(bottomRadius, rect.height / 2)

        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - radius, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - radius),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.closeSubpath()

        return path
    }
}

private struct EqualizerBars: View {
    let isAnimating: Bool
    @State private var phase = false

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(Color.white.opacity(0.82))
                    .frame(width: 3, height: barHeight(for: index))
                    .animation(
                        isAnimating
                            ? .easeInOut(duration: 0.45 + Double(index) * 0.08).repeatForever(autoreverses: true)
                            : .default,
                        value: phase
                    )
            }
        }
        .frame(width: 22, height: 22)
        .onAppear {
            phase = true
        }
        .onChange(of: isAnimating) { _, playing in
            phase = playing
        }
    }

    private func barHeight(for index: Int) -> CGFloat {
        guard isAnimating else { return 11 }
        let activeHeights: [CGFloat] = phase ? [8, 17, 12] : [16, 9, 18]
        return activeHeights[index]
    }
}
