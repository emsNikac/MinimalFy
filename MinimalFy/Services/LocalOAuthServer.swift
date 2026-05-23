import Foundation
import Network

struct OAuthCallback {
    let code: String
    let state: String
}

final class LocalOAuthServer {
    private let queue = DispatchQueue(label: "MinimalFy.LocalOAuthServer")
    private var listener: NWListener?
    private var hasCompleted = false

    func start(onCallback: @escaping (Result<OAuthCallback, Error>) -> Void) throws {
        let parameters = NWParameters.tcp

        let listener = try NWListener(using: parameters, on: 8888)
        self.listener = listener

        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            if case .failed(let error) = state {
                self.complete(.failure(error), onCallback: onCallback)
            }
        }

        listener.newConnectionHandler = { [weak self] connection in
            self?.receive(connection: connection, onCallback: onCallback)
        }

        listener.start(queue: queue)
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func receive(connection: NWConnection, onCallback: @escaping (Result<OAuthCallback, Error>) -> Void) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, error in
            guard let self else { return }

            if let error {
                self.sendResponse(connection: connection, title: "MinimalFy", message: "Could not read the Spotify callback.")
                self.complete(.failure(error), onCallback: onCallback)
                return
            }

            guard let data,
                  let request = String(data: data, encoding: .utf8),
                  let firstLine = request.components(separatedBy: "\r\n").first else {
                self.sendResponse(connection: connection, title: "MinimalFy", message: "Invalid Spotify callback.")
                self.complete(.failure(SpotifyAuthError.invalidCallback), onCallback: onCallback)
                return
            }

            let pieces = firstLine.split(separator: " ")
            guard pieces.count >= 2 else {
                self.sendResponse(connection: connection, title: "MinimalFy", message: "Invalid Spotify callback.")
                self.complete(.failure(SpotifyAuthError.invalidCallback), onCallback: onCallback)
                return
            }

            let path = String(pieces[1])
            guard let components = URLComponents(string: "http://127.0.0.1:8888\(path)") else {
                self.sendResponse(connection: connection, title: "MinimalFy", message: "Invalid Spotify callback URL.")
                self.complete(.failure(SpotifyAuthError.invalidCallback), onCallback: onCallback)
                return
            }

            if let errorValue = components.queryItems?.first(where: { $0.name == "error" })?.value {
                self.sendResponse(connection: connection, title: "Spotify Login Failed", message: "Spotify returned: \(errorValue)")
                self.complete(.failure(SpotifyAuthError.oauthRejected(errorValue)), onCallback: onCallback)
                return
            }

            guard let code = components.queryItems?.first(where: { $0.name == "code" })?.value,
                  let state = components.queryItems?.first(where: { $0.name == "state" })?.value else {
                self.sendResponse(connection: connection, title: "MinimalFy", message: "Missing authorization code.")
                self.complete(.failure(SpotifyAuthError.invalidCallback), onCallback: onCallback)
                return
            }

            self.sendResponse(connection: connection, title: "MinimalFy Connected", message: "You can close this browser tab and return to MinimalFy.")
            self.complete(.success(OAuthCallback(code: code, state: state)), onCallback: onCallback)
        }
    }

    private func complete(_ result: Result<OAuthCallback, Error>, onCallback: @escaping (Result<OAuthCallback, Error>) -> Void) {
        guard !hasCompleted else { return }
        hasCompleted = true
        stop()
        onCallback(result)
    }

    private func sendResponse(connection: NWConnection, title: String, message: String) {
        let html = """
        <!doctype html>
        <html>
        <head><meta charset="utf-8"><title>\(title)</title></head>
        <body style="font: 15px -apple-system, BlinkMacSystemFont, sans-serif; padding: 32px;">
        <h2>\(title)</h2>
        <p>\(message)</p>
        </body>
        </html>
        """

        let body = Data(html.utf8)
        let header = """
        HTTP/1.1 200 OK\r
        Content-Type: text/html; charset=utf-8\r
        Content-Length: \(body.count)\r
        Connection: close\r
        \r

        """

        var response = Data(header.utf8)
        response.append(body)

        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}
