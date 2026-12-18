import Foundation
import UniformTypeIdentifiers

struct PlanistaClient {
    var session: URLSession = .shared

    func publish(to root: URL, data: Data, contentType: String) async throws -> URL {
        if data.isEmpty {
            throw PlanistaError.emptyFile
        }

        var request = URLRequest(url: root)
        request.httpMethod = "POST"
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        request.timeoutInterval = 120

        let (body, response) = try await session.data(for: request)
        let http = try httpResponse(response)

        switch http.statusCode {
        case 201, 200:
            if let location = http.value(forHTTPHeaderField: "Location"),
               let url = URL(string: location)
            {
                return url
            }
            let text = String(data: body, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let url = URL(string: text) {
                return url
            }
            throw PlanistaError.badPermalink
        case 400:
            throw PlanistaError.emptyFile
        case 415:
            throw PlanistaError.missingType
        case 507:
            throw PlanistaError.serverFull
        default:
            throw PlanistaError.http(http.statusCode, message(from: body))
        }
    }

    func health(at root: URL) async throws {
        let url = root.appending(path: "healthz")
        let (body, response) = try await session.data(from: url)
        let http = try httpResponse(response)
        let text = String(data: body, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard http.statusCode == 200, text == "ok" else {
            throw PlanistaError.unreachable
        }
    }

    func wipe(root: URL, key: String) async throws {
        guard let token = Self.wipeToken(from: key) else {
            throw PlanistaError.badWipeKey
        }

        var request = URLRequest(url: root.appending(path: token))
        request.httpMethod = "POST"
        request.timeoutInterval = 60

        let (body, response) = try await session.data(for: request)
        let http = try httpResponse(response)

        switch http.statusCode {
        case 200, 204:
            return
        case 404:
            throw PlanistaError.wipeExpired
        default:
            throw PlanistaError.http(http.statusCode, message(from: body))
        }
    }

    static func normalizedRoot(from raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.hasSuffix("/") {
            text.removeLast()
        }
        if !text.contains("://") {
            text = "https://\(text)"
        }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil
        else {
            return nil
        }
        return url
    }

    static func wipeToken(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "'\""))

        if let match = text.range(of: #"https?://[^\s'\"]+"#, options: .regularExpression) {
            text = String(text[match])
        }

        if let url = URL(string: text), url.host != nil {
            let token = url.lastPathComponent
            return isWipeToken(token) ? token : nil
        }

        let last = text.split(separator: "/").last.map(String.init) ?? text
        return isWipeToken(last) ? last : nil
    }

    static func mimeType(for type: UTType?, filename: String) -> String {
        if let mime = type?.preferredMIMEType {
            return mime
        }
        if let ext = filename.split(separator: ".").last {
            if let inferred = UTType(filenameExtension: String(ext))?.preferredMIMEType {
                return inferred
            }
        }
        return "application/octet-stream"
    }

    private static func isWipeToken(_ value: String) -> Bool {
        value.count == 32
            && value.unicodeScalars.allSatisfy { scalar in
                CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_"
            }
    }

    private func httpResponse(_ response: URLResponse) throws -> HTTPURLResponse {
        guard let http = response as? HTTPURLResponse else {
            throw PlanistaError.unreachable
        }
        return http
    }

    private func message(from body: Data) -> String? {
        let text = String(data: body, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }
}

enum PlanistaError: LocalizedError {
    case missingRoot
    case emptyFile
    case missingType
    case serverFull
    case badPermalink
    case badWipeKey
    case wipeExpired
    case unreachable
    case http(Int, String?)

    var errorDescription: String? {
        switch self {
        case .missingRoot:
            "Add a Planista URL in Settings first."
        case .emptyFile:
            "That file was empty."
        case .missingType:
            "The server rejected the file type."
        case .serverFull:
            "The server is full. Wipe it or raise PLANISTA_MAX_PLANS."
        case .badPermalink:
            "Upload worked, but the permalink was missing."
        case .badWipeKey:
            "That does not look like a wipe key."
        case .wipeExpired:
            "That key is wrong or already expired."
        case .unreachable:
            "Could not reach the server."
        case .http(let code, let message):
            if let message, !message.isEmpty {
                "Server returned \(code): \(message)"
            } else {
                "Server returned \(code)."
            }
        }
    }
}
