import Foundation

struct SpotifyToken: Codable, Equatable {
    var accessToken: String
    var refreshToken: String
    var tokenType: String
    var scope: String?
    var expiryDate: Date

    var isExpiringSoon: Bool {
        Date().addingTimeInterval(60) >= expiryDate
    }
}
