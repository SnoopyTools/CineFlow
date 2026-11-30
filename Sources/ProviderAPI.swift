import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Configurable transport. No assumed provider-specific wire schema.
struct ProviderAPI {
    enum Method: String, CaseIterable, Identifiable { case get = "GET", postJSON = "POST JSON", postForm = "POST form", postMultipart = "POST multipart"; var id: String { rawValue } }
    enum Failure: LocalizedError {
        case invalidURL, invalidParameters, invalidPath, status(Int), oversized, unsupportedResponse
        var errorDescription: String? {
            switch self {
            case .invalidURL: return "Enter a valid HTTPS API URL."
            case .invalidParameters: return "Parameters must be a JSON object with string values."
            case .invalidPath: return "Response path was not found."
            case .status(let code): return "Server returned HTTP \(code)."
            case .oversized: return "Response exceeds the 8 MB limit."
            case .unsupportedResponse: return "The provider did not return JSON or Base64-wrapped JSON. An authorised response specification is required."
            }
        }
    }
    static func request(address: String, method: Method, parameters: String) throws -> URLRequest {
        guard var components = URLComponents(string: address), components.scheme == "https", let host = components.host, !host.isEmpty, components.user == nil, components.password == nil, components.fragment == nil else { throw Failure.invalidURL }
        guard let pairs = (try? JSONSerialization.jsonObject(with: Data(parameters.utf8))) as? [String: String] else { throw Failure.invalidParameters }
        let items = pairs.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        if method == .get { components.queryItems = (components.queryItems ?? []) + items }
        guard let url = components.url else { throw Failure.invalidURL }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        switch method {
        case .get: request.httpMethod = "GET"
        case .postJSON:
            request.httpMethod = "POST"; request.setValue("application/json", forHTTPHeaderField: "Content-Type"); request.httpBody = try JSONSerialization.data(withJSONObject: pairs, options: [.sortedKeys])
        case .postForm:
            request.httpMethod = "POST"; request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
            func encode(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
            request.httpBody = Data(items.map { encode($0.name) + "=" + encode($0.value ?? "") }.joined(separator: "&").utf8)
        case .postMultipart:
            request.httpMethod = "POST"
            let safeName = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-")
            guard items.allSatisfy({ !$0.name.isEmpty && $0.name.unicodeScalars.allSatisfy { safeName.contains($0) } }) else { throw Failure.invalidParameters }
            let boundary = "CineFlow-" + UUID().uuidString
            var body = Data()
            for item in items {
                body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(item.name)\"\r\n\r\n".utf8))
                body.append(Data((item.value ?? "").utf8))
                body.append(Data("\r\n".utf8))
            }
            body.append(Data("--\(boundary)--\r\n".utf8))
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        return request
    }
    static func extract(_ data: Data, path: String) throws -> Data {
        guard data.count <= 8 * 1024 * 1024 else { throw Failure.oversized }
        var node: Any
        if let direct = try? JSONSerialization.jsonObject(with: data) {
            node = direct
        } else if let text = String(data: data, encoding: .utf8),
                  let decoded = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let plain = try? JSONSerialization.jsonObject(with: decoded) {
            // Standard transport encoding only. Never attempt to decrypt an
            // opaque provider response without its authorised specification.
            node = plain
        } else {
            throw Failure.unsupportedResponse
        }
        for key in path.split(separator: ".") {
            guard let next = (node as? [String: Any])?[String(key)] else { throw Failure.invalidPath }; node = next
        }
        return try JSONSerialization.data(withJSONObject: node, options: [.fragmentsAllowed, .sortedKeys])
    }
    static func fetch(address: String, method: Method, parameters: String, path: String) async throws -> Data {
        let request = try request(address: address, method: method, parameters: parameters)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.url?.scheme == "https" else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(http.statusCode) else { throw Failure.status(http.statusCode) }
        return try extract(data, path: path)
    }
}
