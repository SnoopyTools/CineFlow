import Foundation
import CoreFoundation

// Field names verified in the decoded application configuration. The
// enclosing wire schema, category IDs and playback structure are not verified.
enum RoChoiceCatalogue {
    enum Failure: LocalizedError {
        case invalidCategory, missingList, malformedRow(Int), duplicateID(String)
        var errorDescription: String? {
            switch self {
            case .invalidCategory: return "Choose Movie or TV for the selected catalogue."
            case .missingList: return "No unambiguous vod_list found. Specify the response path."
            case .malformedRow(let row): return "Missing vod_id or vod_name in row \(row + 1)."
            case .duplicateID(let id): return "Duplicate content identifier: \(id)"
            }
        }
    }

    static func decode(_ data: Data, kind: String, namespace: String) throws -> [Film] {
        guard ["Movie", "TV", "Unclassified"].contains(kind) else { throw Failure.invalidCategory }
        guard data.count <= 8 * 1024 * 1024 else { throw ProviderAPI.Failure.oversized }
        let root = try JSONSerialization.jsonObject(with: data)
        func lists(_ value: Any, depth: Int) -> [[[String: Any]]] {
            guard depth < 12 else { return [] }
            if let object = value as? [String: Any] {
                var result: [[[String: Any]]] = []
                for (key, child) in object {
                    if key == "vod_list", let rows = child as? [[String: Any]] { result.append(rows) }
                    else { result += lists(child, depth: depth + 1) }
                }
                return result
            }
            if let array = value as? [Any] { return array.flatMap { lists($0, depth: depth + 1) } }
            return []
        }
        let rows: [[String: Any]]
        if let array = root as? [[String: Any]], array.isEmpty || array.allSatisfy({ $0["vod_id"] != nil }) { rows = array }
        else {
            let candidates = lists(root, depth: 0)
            guard candidates.count == 1, let list = candidates.first else { throw Failure.missingList }
            rows = list
        }
        var seen = Set<String>()
        return try rows.enumerated().map { index, row in
            guard let key = ResponseMapper.identifier(row["vod_id"]), let title = row["vod_name"] as? String, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.malformedRow(index) }
            guard seen.insert(key).inserted else { throw Failure.duplicateID(key) }
            let id = ResponseMapper.stableID(namespace: namespace, key: key)
            func text(_ key: String) -> String? {
                guard let value = row[key] as? String else { return nil }
                let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return clean.isEmpty ? nil : clean
            }
            func scalar(_ key: String) -> String? {
                text(key) ?? ResponseMapper.identifier(row[key])
            }
            let image = ["vod_pic_url", "vod_pic"].compactMap { text($0).flatMap(URL.init(string:)) }.first { CatalogueClient.validHTTPS($0) }
            let total = scalar("vod_total").flatMap(Int.init).flatMap { $0 >= 0 ? $0 : nil }
            let metadata = ProviderMetadata(cast: text("vod_actor"), director: text("vod_director"), region: text("vod_area"), score: text("vod_douban_score") ?? (row["vod_douban_score"] as? NSNumber).flatMap { number in
                guard CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite else { return nil }
                return number.stringValue
            }, episodeTotal: total, seriesProgress: scalar("vod_serial"), completionCode: scalar("vod_isend"), categoryID: scalar("type_id"), parentCategoryID: scalar("type_pid"))
            // Preserve provider codes without guessing their semantics.
            let optionalMetadata = metadata == ProviderMetadata() ? nil : metadata
            let year = ResponseMapper.identifier(row["vod_year"]).flatMap(Int.init)
            let declaredKind = row["kind"] as? String
            let resolvedKind = kind == "Unclassified" && ["Movie", "TV"].contains(declaredKind ?? "") ? (declaredKind ?? kind) : kind
            return Film(id: id, title: title, kind: resolvedKind, genre: row["vod_tag"] as? String ?? "", url: nil, artwork: image, synopsis: row["vod_blurb"] as? String, year: year, providerID: key, providerNamespace: namespace, providerMetadata: optionalMetadata)
        }
    }
}
