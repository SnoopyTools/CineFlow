import Foundation
import CoreFoundation

// User-supplied mapping; no assumed provider wire schema.
enum ResponseMapper {
    enum Failure: LocalizedError {
        case invalidMapping, invalidRows, invalidField(String, Int)
        var errorDescription: String? {
            switch self {
            case .invalidMapping: return "Mapping must specify id, title and kind field paths. URL is optional."
            case .invalidRows: return "Response path must contain an array of objects."
            case let .invalidField(field, row): return "Invalid or missing \(field) in row \(row + 1)."
            }
        }
    }
    static func value(_ object: Any, _ path: String) -> Any? {
        var node: Any = object
        for key in path.split(separator: ".") {
            guard let next = (node as? [String: Any])?[String(key)] else { return nil }; node = next
        }
        return node
    }
    static func identifier(_ value: Any?) -> String? {
        if let string = value as? String { return string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : string }
        if let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), !(["f", "d"].contains(String(cString: n.objCType))) { return n.stringValue }
        return nil
    }
    // Deterministic local IDs; not a security hash. Namespace separates providers.
    static func stableID(namespace: String, key: String) -> UUID {
        let bytes = Array("\(namespace.utf8.count):\(namespace)\(key)".utf8)
        func fnv(_ seed: UInt64, _ bytes: [UInt8]) -> UInt64 {
            bytes.reduce(seed) { ($0 ^ UInt64($1)) &* 1099511628211 }
        }
        let a = fnv(14695981039346656037, bytes), b = fnv(7809847782465536322, Array(bytes.reversed()))
        var v = [UInt8]()
        for n in [a,b] { for shift in stride(from: 56, through: 0, by: -8) { v.append(UInt8(truncatingIfNeeded: n >> shift)) } }
        v[6] = (v[6] & 15) | 128; v[8] = (v[8] & 63) | 128
        return UUID(uuid: (v[0],v[1],v[2],v[3],v[4],v[5],v[6],v[7],v[8],v[9],v[10],v[11],v[12],v[13],v[14],v[15]))
    }
    static func map(_ data: Data, mapping: String, namespace: String = "") throws -> Data {
        guard data.count <= 8 * 1024 * 1024 else { throw ProviderAPI.Failure.oversized }
        guard let fields = (try? JSONSerialization.jsonObject(with: Data(mapping.utf8))) as? [String: String], ["id", "title", "kind"].allSatisfy({ !(fields[$0] ?? "").isEmpty }) else { throw Failure.invalidMapping }
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw Failure.invalidRows }
        let movie = fields["movieValue"] ?? "Movie", tv = fields["tvValue"] ?? "TV"
        guard movie != tv else { throw Failure.invalidMapping }
        var output: [[String: Any]] = []
        var ids = Set<UUID>()
        for (index, row) in rows.enumerated() {
            func field(_ name: String) -> Any? { fields[name].flatMap { value(row, $0) } }
            guard let key = identifier(field("id")) else { throw Failure.invalidField("id", index) }
            // Preserve previous UUID imports; scope other IDs by provider.
            let id = UUID(uuidString: key) ?? stableID(namespace: namespace, key: key)
            guard ids.insert(id).inserted else { throw Failure.invalidField("unique id", index) }
            guard let title = field("title") as? String, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.invalidField("title", index) }
            guard let kind = identifier(field("kind")), kind == movie || kind == tv else { throw Failure.invalidField("kind", index) }
            var item: [String: Any] = ["id":id.uuidString, "providerID":key, "providerNamespace":namespace, "title":title, "kind":kind == movie ? "Movie" : "TV", "genre":field("genre") as? String ?? ""]
            if let raw = field("url"), !(raw is NSNull) {
                guard let string = raw as? String else { throw Failure.invalidField("url", index) }
                if !string.isEmpty { guard let url = URL(string: string), CatalogueClient.validHTTPS(url) else { throw Failure.invalidField("HTTPS url", index) }; item["url"] = string }
            }
            for name in ["artwork", "synopsis", "year", "episodes"] { if let v = field(name), !(v is NSNull) { item[name] = v } }
            output.append(item)
        }
        return try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys])
    }
}
