import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct Film: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var kind: String
    var genre: String
    var url: URL?
    var artwork: URL? = nil
    var synopsis: String? = nil
    var year: Int? = nil
    var episodes: [Episode]? = nil
    var providerID: String? = nil
    var providerNamespace: String? = nil
    var providerMetadata: ProviderMetadata? = nil
}

// Optional metadata; older saved libraries remain decodable.
struct ProviderMetadata: Codable, Hashable {
    var cast: String? = nil
    var director: String? = nil
    var region: String? = nil
    var score: String? = nil
    var episodeTotal: Int? = nil
    var seriesProgress: String? = nil
    var completionCode: String? = nil
    var categoryID: String? = nil
    var parentCategoryID: String? = nil
}

struct Episode: Codable, Identifiable, Hashable {
    let id: UUID
    let season: Int
    let number: Int
    let title: String
    let url: URL?
}

struct CatalogueClient {
    static func fetch(_ address: String) async throws -> [Film] {
        guard let url = URL(string: address), url.scheme == "https", url.host != nil, url.user == nil, url.password == nil else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), http.url?.scheme == "https" else { throw URLError(.badServerResponse) }
        return try decode(data)
    }
    static func validHTTPS(_ url: URL) -> Bool { url.scheme == "https" && url.host != nil && url.user == nil && url.password == nil }
    static func decode(_ data: Data) throws -> [Film] {
        let films = try JSONDecoder().decode([Film].self, from: data)
        guard Set(films.map(\.id)).count == films.count, films.allSatisfy({ ($0.url.map { validHTTPS($0) } ?? true) && ["Movie", "TV"].contains($0.kind) && !$0.title.isEmpty && ($0.artwork.map { validHTTPS($0) } ?? true) && ($0.episodes ?? []).allSatisfy { ($0.url.map { validHTTPS($0) } ?? true) && $0.season > 0 && $0.number > 0 } && Set(($0.episodes ?? []).map(\.id)).count == ($0.episodes ?? []).count }) else { throw URLError(.cannotDecodeContentData) }
        return films
    }
}

