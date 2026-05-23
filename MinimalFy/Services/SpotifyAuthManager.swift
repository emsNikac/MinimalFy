import AppKit
import Combine
import CryptoKit
import Foundation
import Security

@MainActor
final class SpotifyAuthManager: ObservableObject {
    @Published private(set) var state: AuthState = .idle

    private let tokenStore: SpotifyTokenStore
    private var currentToken: SpotifyToken?
    private var callbackServer: LocalOAuthServer?

    init(tokenStore: SpotifyTokenStore) {
        self.tokenStore = tokenStore
        currentToken = try? tokenStore.loadToken()
        state = currentToken == nil ? .idle : .authenticated
    }

    var hasStoredToken: Bool {
        currentToken != nil
    }

    func signIn() async throws {
        state = .connecting
        let configuration = try SpotifyConfiguration.loadFromBundle()

        let verifier = try PKCE.generateCodeVerifier()
        let challenge = PKCE.codeChallenge(for: verifier)
        let oauthState = try PKCE.generateState()
        let authURL = try makeAuthorizationURL(
            configuration: configuration,
            codeChallenge: challenge,
            state: oauthState
        )

        let server = LocalOAuthServer()
        callbackServer = server
        defer {
            callbackServer = nil
            server.stop()
        }

        do {
            let callback = try await waitForOAuthCallback(server: server, authorizationURL: authURL)
            guard callback.state == oauthState else {
                throw SpotifyAuthError.stateMismatch
            }

            let response = try await exchangeAuthorizationCode(
                callback.code,
                verifier: verifier,
                configuration: configuration
            )

            let token = SpotifyToken(
                accessToken: response.accessToken,
                refreshToken: response.refreshToken ?? "",
                tokenType: response.tokenType,
                scope: response.scope,
                expiryDate: Date().addingTimeInterval(TimeInterval(response.expiresIn))
            )

            try tokenStore.saveToken(token)
            currentToken = token
            state = .authenticated
        } catch {
            state = .failed(error.localizedDescription)
            throw error
        }
    }

    func reconnect() async throws {
        try? tokenStore.deleteToken()
        currentToken = nil
        state = .idle
        try await signIn()
    }

    func logout() {
        try? tokenStore.deleteToken()
        currentToken = nil
        state = .idle
    }

    func validAccessToken() async throws -> String {
        guard let token = currentToken else {
            throw SpotifyAuthError.notAuthenticated
        }

        // Spotify access tokens are short lived. Refresh just before expiry so API calls
        // do not race the expiration time while the app polls every two seconds.
        if token.isExpiringSoon {
            return try await refreshAccessToken()
        }

        return token.accessToken
    }

    @discardableResult
    func refreshAccessToken() async throws -> String {
        guard let token = currentToken, !token.refreshToken.isEmpty else {
            throw SpotifyAuthError.notAuthenticated
        }

        state = .refreshing
        let configuration = try SpotifyConfiguration.loadFromBundle()

        guard let url = URL(string: "https://accounts.spotify.com/api/token") else {
            throw SpotifyAuthError.invalidAuthorizationURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = [
            "client_id": configuration.clientID,
            "grant_type": "refresh_token",
            "refresh_token": token.refreshToken
        ].formURLEncodedData()

        let response = try await performTokenRequest(request)
        let refreshed = SpotifyToken(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken ?? token.refreshToken,
            tokenType: response.tokenType,
            scope: response.scope ?? token.scope,
            expiryDate: Date().addingTimeInterval(TimeInterval(response.expiresIn))
        )

        try tokenStore.saveToken(refreshed)
        currentToken = refreshed
        state = .authenticated
        return refreshed.accessToken
    }

    private func waitForOAuthCallback(server: LocalOAuthServer, authorizationURL: URL) async throws -> OAuthCallback {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                do {
                    try server.start { result in
                        continuation.resume(with: result)
                    }
                    NSWorkspace.shared.open(authorizationURL)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            server.stop()
        }
    }

    private func makeAuthorizationURL(configuration: SpotifyConfiguration, codeChallenge: String, state: String) throws -> URL {
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: configuration.clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: configuration.redirectURI),
            URLQueryItem(name: "scope", value: SpotifyConfiguration.requiredScopes.joined(separator: " ")),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "state", value: state)
        ]

        guard let url = components?.url else {
            throw SpotifyAuthError.invalidAuthorizationURL
        }

        return url
    }

    private func exchangeAuthorizationCode(
        _ code: String,
        verifier: String,
        configuration: SpotifyConfiguration
    ) async throws -> SpotifyTokenResponse {
        guard let url = URL(string: "https://accounts.spotify.com/api/token") else {
            throw SpotifyAuthError.invalidAuthorizationURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        // Authorization Code with PKCE proves this app initiated the browser login.
        // No client secret is used or stored in the macOS app.
        request.httpBody = [
            "client_id": configuration.clientID,
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": configuration.redirectURI,
            "code_verifier": verifier
        ].formURLEncodedData()

        return try await performTokenRequest(request)
    }

    private func performTokenRequest(_ request: URLRequest) async throws -> SpotifyTokenResponse {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SpotifyAuthError.invalidServerResponse
        }

        guard (200..<300).contains(http.statusCode) else {
            if let spotifyError = try? JSONDecoder().decode(SpotifyErrorResponse.self, from: data),
               let message = spotifyError.errorDescription ?? spotifyError.error {
                throw SpotifyAuthError.tokenExchangeFailed(message)
            }
            throw SpotifyAuthError.tokenExchangeFailed("Spotify returned HTTP \(http.statusCode).")
        }

        return try JSONDecoder().decode(SpotifyTokenResponse.self, from: data)
    }
}

enum AuthState: Equatable {
    case idle
    case connecting
    case refreshing
    case authenticated
    case failed(String)
}

enum SpotifyAuthError: LocalizedError {
    case configurationMissing(String)
    case invalidAuthorizationURL
    case invalidCallback
    case invalidServerResponse
    case notAuthenticated
    case oauthRejected(String)
    case stateMismatch
    case tokenExchangeFailed(String)

    var errorDescription: String? {
        switch self {
        case .configurationMissing(let message):
            return message
        case .invalidAuthorizationURL:
            return "Could not build the Spotify authorization URL."
        case .invalidCallback:
            return "Spotify returned an invalid callback."
        case .invalidServerResponse:
            return "Spotify returned an invalid response."
        case .notAuthenticated:
            return "Connect Spotify to continue."
        case .oauthRejected(let message):
            return "Spotify login was cancelled or rejected: \(message)."
        case .stateMismatch:
            return "Spotify login state did not match. Please try again."
        case .tokenExchangeFailed(let message):
            return "Spotify token exchange failed: \(message)"
        }
    }
}

enum PKCE {
    static func generateCodeVerifier() throws -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        var bytes = [UInt8](repeating: 0, count: 64)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw SpotifyAuthError.invalidServerResponse
        }

        let characters = bytes.map { alphabet[Int($0) % alphabet.count] }
        return String(characters)
    }

    static func generateState() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw SpotifyAuthError.invalidServerResponse
        }
        return Data(bytes).base64URLEncodedString()
    }

    static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64URLEncodedString()
    }
}

private extension Dictionary where Key == String, Value == String {
    func formURLEncodedData() -> Data {
        let body = map { key, value in
            "\(key.formEncoded)=\(value.formEncoded)"
        }
        .sorted()
        .joined(separator: "&")

        return Data(body.utf8)
    }
}

private extension String {
    var formEncoded: String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? self
    }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
