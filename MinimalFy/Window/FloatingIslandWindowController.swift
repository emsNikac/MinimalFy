import AppKit
import SwiftUI

@MainActor
final class FloatingIslandWindowController: NSWindowController {
    private enum Layout {
        static let windowSize = NSSize(
            width: DynamicIslandMetrics.hoverWidth,
            height: DynamicIslandMetrics.hoverHeight
        )
    }

    private let playbackViewModel: PlaybackViewModel
    private var eventMonitors: [Any] = []

    var isVisible: Bool {
        window?.isVisible ?? false
    }

    init(viewModel: PlaybackViewModel) {
        playbackViewModel = viewModel

        let panel = FloatingPanel(
            contentRect: NSRect(origin: .zero, size: Layout.windowSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.acceptsMouseMovedEvents = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.ignoresMouseEvents = true

        super.init(window: panel)

        let rootView = DynamicIslandView(viewModel: viewModel)
        panel.contentView = NSHostingView(rootView: rootView)
        resetToTopCenter()
        installMousePassThroughTracking()
        updateMousePassThrough()
    }

    required init?(coder: NSCoder) {
        nil
    }

    deinit {
        eventMonitors.forEach(NSEvent.removeMonitor)
    }

    func showIsland() {
        resetToTopCenterIfNeeded()
        window?.orderFrontRegardless()
        updateMousePassThrough()
    }

    func hideIsland() {
        window?.orderOut(nil)
    }

    func resetToTopCenter() {
        guard let window else { return }
        window.setFrame(topCenteredFrame(), display: true)
        updateMousePassThrough()
    }

    private func resetToTopCenterIfNeeded() {
        guard let window, window.frame == .zero else { return }
        resetToTopCenter()
    }

    private func topCenteredFrame() -> NSRect {
        let screenFrame = NSScreen.main?.frame ?? NSScreen.screens.first?.frame ?? .zero
        let x = screenFrame.midX - Layout.windowSize.width / 2
        let y = screenFrame.maxY - Layout.windowSize.height
        return NSRect(origin: NSPoint(x: x, y: y), size: Layout.windowSize)
    }

    private func installMousePassThroughTracking() {
        let mask: NSEvent.EventTypeMask = [
            .mouseMoved,
            .leftMouseDragged,
            .rightMouseDragged,
            .otherMouseDragged
        ]

        if let globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            Task { @MainActor in
                self?.updateMousePassThrough()
            }
        }) {
            eventMonitors.append(globalMonitor)
        }

        if let localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.updateMousePassThrough()
            return event
        }) {
            eventMonitors.append(localMonitor)
        }
    }

    private func updateMousePassThrough() {
        guard let window, window.isVisible else { return }

        let mouseLocation = NSEvent.mouseLocation
        let shouldReceiveMouse = interactiveIslandFrame().contains(mouseLocation)
        window.ignoresMouseEvents = !shouldReceiveMouse
        playbackViewModel.setHovering(shouldReceiveMouse)
    }

    private func interactiveIslandFrame() -> NSRect {
        guard let window else { return .zero }

        let islandWidth = playbackViewModel.isExpanded
            ? DynamicIslandMetrics.expandedWidth
            : DynamicIslandMetrics.compactWidth
        let width = islandWidth + DynamicIslandMetrics.hoverHorizontalTolerance * 2
        let height = DynamicIslandMetrics.height + DynamicIslandMetrics.hoverBottomTolerance
        let x = window.frame.midX - width / 2
        let y = window.frame.maxY - height

        return NSRect(x: x, y: y, width: width, height: height)
    }
}

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
