import Foundation

struct SpotifyConfiguration {
    let clientID: String
    let redirectURI: String

    static let requiredScopes = [
        "user-read-playback-state",
        "user-modify-playback-state",
        "user-read-currently-playing",
        "playlist-read-private",
        "playlist-read-collaborative",
        "user-read-private"
    ]

    static func loadFromBundle() throws -> SpotifyConfiguration {
        guard let url = Bundle.main.url(forResource: "SpotifyConfig", withExtension: "plist") else {
            throw SpotifyAuthError.configurationMissing("SpotifyConfig.plist is missing from the app bundle.")
        }

        let data = try Data(contentsOf: url)
        guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw SpotifyAuthError.configurationMissing("SpotifyConfig.plist could not be read.")
        }

        let clientID = (plist["SpotifyClientID"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let redirectURI = (plist["SpotifyRedirectURI"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !clientID.isEmpty, clientID != "PASTE_YOUR_SPOTIFY_CLIENT_ID_HERE" else {
            throw SpotifyAuthError.configurationMissing("Add your Spotify Client ID in SpotifyConfig.local.plist, then rebuild the app.")
        }

        guard redirectURI == "http://127.0.0.1:8888/callback" else {
            throw SpotifyAuthError.configurationMissing("Redirect URI must be http://127.0.0.1:8888/callback.")
        }

        return SpotifyConfiguration(clientID: clientID, redirectURI: redirectURI)
    }
}
