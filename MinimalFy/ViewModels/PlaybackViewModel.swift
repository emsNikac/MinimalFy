import Combine
import Foundation

@MainActor
final class PlaybackViewModel: ObservableObject {
    @Published private(set) var status: PlaybackStatus = .notConnected
    @Published private(set) var playback: PlaybackSnapshot?
    @Published private(set) var isBusy = false
    @Published private(set) var isExpanded = false

    private let authManager: SpotifyAuthManager
    private let apiClient: SpotifyAPIClient
    private var pollingTask: Task<Void, Never>?
    private var hoverExitTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    private var isHovered = false
    private var isPinnedExpanded = false

    init(authManager: SpotifyAuthManager, apiClient: SpotifyAPIClient) {
        self.authManager = authManager
        self.apiClient = apiClient
        bindAuthState()
    }

    func start() {
        if authManager.hasStoredToken {
            status = .loading
            startPolling()
        } else {
            status = .notConnected
        }
    }

    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
        hoverExitTask?.cancel()
        hoverExitTask = nil
    }

    func connect() async {
        guard !isBusy else { return }
        isBusy = true
        status = .connecting

        do {
            try await authManager.signIn()
            status = .loading
            startPolling()
            await refreshPlayback()
        } catch {
            playback = nil
            status = .networkError(error.localizedDescription)
        }

        isBusy = false
    }

    func reconnect() async {
        stopPolling()
        playback = nil
        isBusy = true
        status = .connecting

        do {
            try await authManager.reconnect()
            status = .loading
            startPolling()
            await refreshPlayback()
        } catch {
            status = .networkError(error.localizedDescription)
        }

        isBusy = false
    }

    func refreshPlayback() async {
        guard authManager.hasStoredToken else {
            playback = nil
            status = .notConnected
            return
        }

        do {
            let response = try await apiClient.currentPlayback()
            guard let response, let snapshot = PlaybackSnapshot(response: response) else {
                playback = nil
                status = .nothingPlaying
                return
            }

            playback = snapshot
            status = .connected
        } catch SpotifyAPIError.premiumRequired {
            playback = nil
            status = .premiumRequired
        } catch SpotifyAPIError.noActiveDevice {
            playback = nil
            status = .noActiveDevice
        } catch SpotifyAPIError.rateLimited(let retryAfter) {
            status = .rateLimited(retryAfter)
        } catch SpotifyAuthError.notAuthenticated {
            playback = nil
            status = .notConnected
        } catch {
            status = .networkError(error.localizedDescription)
        }
    }

    func togglePlayPause() async {
        guard let playback else { return }
        await runControl {
            if playback.isPlaying {
                try await self.apiClient.pause()
            } else {
                try await self.apiClient.play()
            }
        }
    }

    func next() async {
        await runControl {
            try await self.apiClient.next()
        }
    }

    func previous() async {
        await runControl {
            try await self.apiClient.previous()
        }
    }

    func setHovering(_ hovering: Bool) {
        if hovering {
            hoverExitTask?.cancel()
            hoverExitTask = nil
            guard !isHovered else { return }
            isHovered = true
            updateExpandedState()
            return
        }

        guard isHovered, hoverExitTask == nil else { return }
        hoverExitTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            await MainActor.run {
                self?.hoverExitTask = nil
                self?.isHovered = false
                self?.updateExpandedState()
            }
        }
    }

    func togglePinnedExpanded() {
        isPinnedExpanded.toggle()
        updateExpandedState()
    }

    private func startPolling() {
        stopPolling()
        pollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.refreshPlayback()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func runControl(_ command: @escaping () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true

        do {
            try await command()
            try? await Task.sleep(for: .milliseconds(350))
            await refreshPlayback()
        } catch SpotifyAPIError.premiumRequired {
            status = .premiumRequired
        } catch SpotifyAPIError.noActiveDevice {
            status = .noActiveDevice
        } catch SpotifyAPIError.rateLimited(let retryAfter) {
            status = .rateLimited(retryAfter)
        } catch {
            status = .networkError(error.localizedDescription)
        }

        isBusy = false
    }

    private func updateExpandedState() {
        isExpanded = isPinnedExpanded || isHovered
    }

    private func bindAuthState() {
        authManager.$state
            .sink { [weak self] authState in
                Task { @MainActor [weak self] in
                    self?.apply(authState: authState)
                }
            }
            .store(in: &cancellables)
    }

    private func apply(authState: AuthState) {
        switch authState {
        case .refreshing:
            status = .refreshingToken
        case .idle where playback == nil:
            status = .notConnected
        case .failed(let message) where playback == nil:
            status = .networkError(message)
        default:
            break
        }
    }
}

enum PlaybackStatus: Equatable {
    case notConnected
    case connecting
    case refreshingToken
    case loading
    case connected
    case nothingPlaying
    case noActiveDevice
    case premiumRequired
    case rateLimited(Int?)
    case networkError(String)

    var message: String {
        switch self {
        case .notConnected:
            return "Connect Spotify"
        case .connecting:
            return "Connecting..."
        case .refreshingToken:
            return "Refreshing Spotify..."
        case .loading:
            return "Loading..."
        case .connected:
            return ""
        case .nothingPlaying:
            return "Nothing playing"
        case .noActiveDevice:
            return "Open Spotify or start playback on a device"
        case .premiumRequired:
            return "Spotify Premium required"
        case .rateLimited(let retryAfter):
            if let retryAfter {
                return "Rate limited. Try again in \(retryAfter)s"
            }
            return "Rate limited. Try again soon"
        case .networkError(let message):
            return message
        }
    }
}
