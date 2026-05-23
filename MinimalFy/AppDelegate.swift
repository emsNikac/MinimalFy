import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var showHideItem: NSMenuItem?
    private var reconnectItem: NSMenuItem?
    private var resetPositionItem: NSMenuItem?

    private var tokenStore: SpotifyTokenStore?
    private var authManager: SpotifyAuthManager?
    private var apiClient: SpotifyAPIClient?
    private var playbackViewModel: PlaybackViewModel?
    private var islandWindowController: FloatingIslandWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let store = SpotifyTokenStore()
        let auth = SpotifyAuthManager(tokenStore: store)
        let api = SpotifyAPIClient(authManager: auth)
        let viewModel = PlaybackViewModel(authManager: auth, apiClient: api)
        let windowController = FloatingIslandWindowController(viewModel: viewModel)

        tokenStore = store
        authManager = auth
        apiClient = api
        playbackViewModel = viewModel
        islandWindowController = windowController

        configureMenuBar()
        windowController.showIsland()
        viewModel.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        playbackViewModel?.stopPolling()
    }

    private func configureMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: 30)
        if let image = NSImage(named: "MenuBarIcon") {
            image.isTemplate = true
            image.size = NSSize(width: 22, height: 22)
            item.button?.image = image
        } else {
            let fallbackImage = NSImage(systemSymbolName: "music.note", accessibilityDescription: "MinimalFy")
            fallbackImage?.size = NSSize(width: 22, height: 22)
            item.button?.image = fallbackImage
        }
        item.button?.imagePosition = .imageOnly
        item.button?.imageScaling = .scaleProportionallyUpOrDown

        let menu = NSMenu()
        menu.delegate = self

        let showHide = NSMenuItem(title: "Hide Island", action: #selector(toggleIsland), keyEquivalent: "")
        showHide.target = self
        menu.addItem(showHide)
        showHideItem = showHide

        let reset = NSMenuItem(title: "Reset to Top Center", action: #selector(resetIslandPosition), keyEquivalent: "")
        reset.target = self
        menu.addItem(reset)
        resetPositionItem = reset

        menu.addItem(.separator())

        let reconnect = NSMenuItem(title: "Reconnect Spotify", action: #selector(reconnectSpotify), keyEquivalent: "")
        reconnect.target = self
        menu.addItem(reconnect)
        reconnectItem = reconnect

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit MinimalFy", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
        statusItem = item
    }

    func menuWillOpen(_ menu: NSMenu) {
        let visible = islandWindowController?.isVisible ?? false
        showHideItem?.title = visible ? "Hide Island" : "Show Island"
        resetPositionItem?.isEnabled = visible
    }

    @objc private func toggleIsland() {
        guard let islandWindowController else { return }
        if islandWindowController.isVisible {
            islandWindowController.hideIsland()
        } else {
            islandWindowController.showIsland()
        }
    }

    @objc private func resetIslandPosition() {
        islandWindowController?.resetToTopCenter()
    }

    @objc private func reconnectSpotify() {
        Task {
            await playbackViewModel?.reconnect()
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
