import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Public, read-only startup attempt. GET is an experimental request method,
// not a verified provider contract. Never impersonate the original app,
// send credentials, or attempt to bypass an authentication error.
enum ProviderStartup {
    struct Result {
        let films: [Film]
        let status: String
        let failed: Bool
    }
    struct Reply {
        let status: Int
        let data: Data
    }

    static func summary(_ reply: Reply) -> String {
        let base = "HTTP \(reply.status)"
        guard reply.data.count <= 8 * 1024 * 1024 else { return base + " (response too large)" }
        guard let value = try? JSONSerialization.jsonObject(with: reply.data, options: [.fragmentsAllowed]) else {
            return base + " (not JSON)"
        }
        if let object = value as? [String: Any] {
            // No response values are logged or exposed: they may contain tokens.
            let safeKeys = object.keys.sorted().prefix(8).map { String($0.prefix(32)) }
            return base + " (JSON keys: " + safeKeys.joined(separator: ", ") + ")"
        }
        if let array = value as? [Any] { return base + " (JSON array, \(array.count) entries)" }
        return base + " (JSON response)"
    }

    static func get(_ endpoint: RoChoiceEndpoint, session: URLSession) async throws -> Reply {
        var request = try ProviderAPI.request(address: endpoint.address, method: .get, parameters: "{}")
        request.timeoutInterval = 12
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              http.url?.scheme == "https",
              http.url?.host?.lowercased() == request.url?.host?.lowercased() else { throw URLError(.badServerResponse) }
        guard data.count <= 8 * 1024 * 1024 else { throw ProviderAPI.Failure.oversized }
        return Reply(status: http.statusCode, data: data)
    }

    static func run() async -> Result {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 18
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var report = ""
        do {
            let initial = try await get(.initialize, session: session)
            report = "Initialisation: " + summary(initial)
            if initial.status == 401 || initial.status == 403 {
                return Result(films: [], status: report + "\nProvider requires authorised access. No further requests sent.", failed: true)
            }
            try Task.checkCancellation()
            let channels = try await get(.channels, session: session)
            report += "\nChannels: " + summary(channels)
            guard (200..<300).contains(channels.status) else {
                return Result(films: [], status: report + "\nThe public GET catalogue request was not accepted.", failed: true)
            }
            do {
                let namespace = URL(string: RoChoiceEndpoint.channels.address)?.host?.lowercased() ?? "rochoice"
                // Category IDs are not documented. Do not guess Movie vs TV.
                let films = try RoChoiceCatalogue.decode(channels.data, kind: "Unclassified", namespace: namespace)
                let result = films.isEmpty ? "\nThe catalogue contained no titles." : "\nReceived \(films.count) unclassified catalogue titles. Playback is not configured."
                return Result(films: films, status: report + result, failed: films.isEmpty)
            } catch {
                return Result(films: [], status: report + "\nCatalogue format not recognised: " + error.localizedDescription, failed: true)
            }
        } catch {
            let errorInfo = error as NSError
            let detail = "Network error: \(error.localizedDescription) (\(errorInfo.domain) \(errorInfo.code))"
            return Result(films: [], status: report.isEmpty ? "Initialisation: " + detail : report + "\nChannels: " + detail, failed: true)
        }
    }
}
