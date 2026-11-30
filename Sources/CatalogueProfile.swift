import Foundation

// Only an explicitly saved, authorised catalogue is refreshed automatically.
struct CatalogueProfile: Codable, Equatable {
    var address: String
    var method: String
    var parameters: String
    var responsePath: String
    var mapping: String
    var roChoiceMapping: Bool
    var kind: String

    func validate() throws {
        guard let verb = ProviderAPI.Method(rawValue: method) else { throw ProviderAPI.Failure.invalidParameters }
        _ = try ProviderAPI.request(address: address, method: verb, parameters: parameters)
        if roChoiceMapping && !["Movie", "TV"].contains(kind) { throw RoChoiceCatalogue.Failure.invalidCategory }
    }
    func decode(_ data: Data) throws -> [Film] {
        let namespace = URL(string: address)?.host?.lowercased() ?? "offline"
        if roChoiceMapping { return try RoChoiceCatalogue.decode(data, kind: kind, namespace: namespace) }
        let converted = mapping.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? data : try ResponseMapper.map(data, mapping: mapping, namespace: namespace)
        return try CatalogueClient.decode(converted)
    }
    func fetch() async throws -> [Film] {
        try validate()
        guard let verb = ProviderAPI.Method(rawValue: method) else { throw ProviderAPI.Failure.invalidParameters }
        let data = try await ProviderAPI.fetch(address: address, method: verb, parameters: parameters, path: responsePath)
        return try decode(data)
    }
}
