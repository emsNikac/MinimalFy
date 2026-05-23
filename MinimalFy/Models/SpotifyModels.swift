import Foundation

struct SpotifyPlaybackResponse: Decodable {
    let device: SpotifyDevice?
    let isPlaying: Bool
    let progressMs: Int?
    let item: SpotifyPlayableItem?
    let currentlyPlayingType: String?

    enum CodingKeys: String, CodingKey {
        case device
        case isPlaying = "is_playing"
        case progressMs = "progress_ms"
        case item
        case currentlyPlayingType = "currently_playing_type"
    }
}

struct SpotifyDevice: Decodable, Equatable {
    let id: String?
    let isActive: Bool?
    let isPrivateSession: Bool?
    let isRestricted: Bool?
    let name: String?
    let type: String?
    let volumePercent: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case isActive = "is_active"
        case isPrivateSession = "is_private_session"
        case isRestricted = "is_restricted"
        case name
        case type
        case volumePercent = "volume_percent"
    }
}

struct SpotifyPlayableItem: Decodable, Equatable {
    let id: String?
    let type: String?
    let name: String
    let durationMs: Int
    let artistNames: [String]
    let artworkURL: URL?

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case name
        case durationMs = "duration_ms"
        case artists
        case album
        case images
        case show
        case publisher
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Unknown"
        durationMs = try container.decodeIfPresent(Int.self, forKey: .durationMs) ?? 0

        let artists = try container.decodeIfPresent([SpotifyArtist].self, forKey: .artists) ?? []
        var displayArtists = artists.compactMap { $0.name }.filter { !$0.isEmpty }

        let show = try container.decodeIfPresent(SpotifyShow.self, forKey: .show)
        if displayArtists.isEmpty, let showName = show?.name, !showName.isEmpty {
            displayArtists = [showName]
        }

        if displayArtists.isEmpty,
           let publisher = try container.decodeIfPresent(String.self, forKey: .publisher),
           !publisher.isEmpty {
            displayArtists = [publisher]
        }

        artistNames = displayArtists

        let album = try container.decodeIfPresent(SpotifyAlbum.self, forKey: .album)
        let itemImages = try container.decodeIfPresent([SpotifyImage].self, forKey: .images) ?? []
        let allImages: [SpotifyImage]
        if let albumImages = album?.images, !albumImages.isEmpty {
            allImages = albumImages
        } else if !itemImages.isEmpty {
            allImages = itemImages
        } else {
            allImages = show?.images ?? []
        }
        artworkURL = allImages.first?.url
    }
}

struct SpotifyArtist: Decodable, Equatable {
    let name: String?
}

struct SpotifyAlbum: Decodable, Equatable {
    let images: [SpotifyImage]
}

struct SpotifyShow: Decodable, Equatable {
    let name: String?
    let images: [SpotifyImage]
}

struct SpotifyImage: Decodable, Equatable {
    let url: URL
    let height: Int?
    let width: Int?
}

struct PlaybackSnapshot: Equatable {
    let title: String
    let subtitle: String
    let artworkURL: URL?
    let progressMs: Int
    let durationMs: Int
    let isPlaying: Bool
    let deviceName: String?

    init?(response: SpotifyPlaybackResponse) {
        guard let item = response.item else { return nil }
        title = item.name
        subtitle = item.artistNames.isEmpty ? "Spotify" : item.artistNames.joined(separator: ", ")
        artworkURL = item.artworkURL
        progressMs = response.progressMs ?? 0
        durationMs = item.durationMs
        isPlaying = response.isPlaying
        deviceName = response.device?.name
    }
}

struct SpotifyTokenResponse: Decodable {
    let accessToken: String
    let tokenType: String
    let scope: String?
    let expiresIn: Int
    let refreshToken: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case scope
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
    }
}

struct SpotifyErrorResponse: Decodable {
    let error: String?
    let errorDescription: String?

    enum CodingKeys: String, CodingKey {
        case error
        case errorDescription = "error_description"
    }
}
