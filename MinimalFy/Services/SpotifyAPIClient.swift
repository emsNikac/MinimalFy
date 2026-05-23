import Foundation

final class SpotifyAPIClient {
    private let authManager: SpotifyAuthManager
    private let decoder = JSONDecoder()

    init(authManager: SpotifyAuthManager) {
        self.authManager = authManager
    }

    func currentPlayback() async throws -> SpotifyPlaybackResponse? {
        let data = try await send(
            path: "/v1/me/player",
            method: "GET",
            allowedNoContent: true
        )

        guard let data, !data.isEmpty else {
            return nil
        }

        return try decoder.decode(SpotifyPlaybackResponse.self, from: data)
    }

    func play() async throws {
        _ = try await send(path: "/v1/me/player/play", method: "PUT", allowedNoContent: true)
    }

    func pause() async throws {
        _ = try await send(path: "/v1/me/player/pause", method: "PUT", allowedNoContent: true)
    }

    func next() async throws {
        _ = try await send(path: "/v1/me/player/next", method: "POST", allowedNoContent: true)
    }

    func previous() async throws {
        _ = try await send(path: "/v1/me/player/previous", method: "POST", allowedNoContent: true)
    }

    private func send(
        path: String,
        method: String,
        allowedNoContent: Bool,
        retryingAfterRefresh: Bool = false
    ) async throws -> Data? {
        let token = try await authManager.validAccessToken()

        guard let url = URL(string: "https://api.spotify.com\(path)") else {
            throw SpotifyAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if method == "PUT" || method == "POST" {
            request.httpBody = Data()
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SpotifyAPIError.invalidResponse
        }

        switch http.statusCode {
        case 200..<300:
            if http.statusCode == 204, allowedNoContent {
                return nil
            }
            return data
        case 401 where !retryingAfterRefresh:
            _ = try await authManager.refreshAccessToken()
            return try await send(
                path: path,
                method: method,
                allowedNoContent: allowedNoContent,
                retryingAfterRefresh: true
            )
        case 401:
            throw SpotifyAPIError.unauthorized
        case 403:
            throw SpotifyAPIError.premiumRequired
        case 404:
            throw SpotifyAPIError.noActiveDevice
        case 429:
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
            throw SpotifyAPIError.rateLimited(retryAfter)
        default:
            throw SpotifyAPIError.httpStatus(http.statusCode)
        }
    }
}

enum SpotifyAPIError: LocalizedError {
    case invalidURL
    case invalidResponse
    case unauthorized
    case premiumRequired
    case noActiveDevice
    case rateLimited(Int?)
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Could not build the Spotify API URL."
        case .invalidResponse:
            return "Spotify returned an invalid response."
        case .unauthorized:
            return "Spotify authorization expired. Reconnect Spotify."
        case .premiumRequired:
            return "Spotify Premium is required for playback control."
        case .noActiveDevice:
            return "Open Spotify or start playback on a device."
        case .rateLimited(let retryAfter):
            if let retryAfter {
                return "Spotify is rate limiting requests. Try again in \(retryAfter) seconds."
            }
            return "Spotify is rate limiting requests. Try again soon."
        case .httpStatus(let status):
            return "Spotify returned HTTP \(status)."
        }
    }
}
