import SwiftUI
import Foundation

struct CatalogueSettings: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var endpoint: String
    var savedProfile: CatalogueProfile?
    var imported: ([Film]) -> Void
    var profileChanged: (CatalogueProfile?) -> Void
    @State private var busy = false
    @State private var status = ""
    @State private var method: ProviderAPI.Method = .get
    @State private var parameters = "{}"
    @State private var responsePath = ""
    @State private var mapping = ""
    @State private var sample = ""
    @State private var route: RoChoiceEndpoint = .channels
    @State private var preview = ""
    @State private var roChoiceMapping = false
    @State private var catalogueKind = "Movie"
    private var profile: CatalogueProfile {
        CatalogueProfile(address: endpoint.trimmingCharacters(in: .whitespacesAndNewlines), method: method.rawValue, parameters: parameters, responsePath: responsePath, mapping: mapping, roChoiceMapping: roChoiceMapping, kind: catalogueKind)
    }
    private func decodeResponse(_ response: Data) throws -> [Film] {
        if roChoiceMapping {
            return try RoChoiceCatalogue.decode(response, kind: catalogueKind, namespace: URL(string: endpoint)?.host?.lowercased() ?? "offline")
        }
        let converted = mapping.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? response : try ResponseMapper.map(response, mapping: mapping, namespace: URL(string: endpoint)?.host?.lowercased() ?? "offline")
        return try CatalogueClient.decode(converted)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("RoChoice API testing") {
                    Picker("Endpoint", selection: $route) { ForEach(RoChoiceEndpoint.allCases) { Text($0.rawValue).tag($0) } }
                    Button("Select endpoint") { endpoint = route.address; preview = "" }
                    Text("Endpoint paths verified from the IPA. Select the documented request method and parameters below before sending an authorised request.").font(.footnote)
                    Button("Inspect JSON response") {
                        busy = true; status = "Connecting…"; preview = ""
                        let address = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
                        let selectedMethod = method, selectedParameters = parameters
                        Task { @MainActor in
                            defer { busy = false }
                            do {
                                let response = try await ProviderAPI.fetch(address: address, method: selectedMethod, parameters: selectedParameters, path: "")
                                preview = String(decoding: response.prefix(65536), as: UTF8.self)
                                status = "JSON received: \(response.count) bytes. Preview limited to 64 KiB."
                            } catch { status = error.localizedDescription }
                        }
                    }.disabled(busy || endpoint != route.address)
                    if !preview.isEmpty { ScrollView { Text(preview).font(.system(.caption, design: .monospaced)).textSelection(.enabled) }.frame(maxHeight: 240) }
                }
                Section("Provider response format") {
                    Toggle("Use RoChoice metadata fields", isOn: $roChoiceMapping)
                    if roChoiceMapping {
                        Picker("Catalogue category", selection: $catalogueKind) { Text("Movies").tag("Movie"); Text("TV shows").tag("TV") }
                        Text("Maps vod_id, vod_name, vod_pic_url, vod_blurb, vod_year and vod_tag from a vod_list or selected array. Category must match the selected list; server category IDs and playback format are unverified.").font(.footnote)
                    }
                    Button("Import pasted response") {
                        do { let response = try ProviderAPI.extract(Data(sample.utf8), path: responsePath); let films = try decodeResponse(response); imported(films); status = "Imported \(films.count) titles from the pasted response." } catch { status = error.localizedDescription }
                    }.disabled(busy || sample.isEmpty)
                }
                Section("Provider") {
                    TextField("HTTPS catalogue URL", text: $endpoint).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Picker("Request method", selection: $method) { ForEach(ProviderAPI.Method.allCases) { Text($0.rawValue).tag($0) } }
                    TextField("Parameters (JSON object)", text: $parameters).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Response path (e.g. data.items)", text: $responsePath).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Connect and enable automatic refresh") {
                        let configuration = profile
                        busy = true; status = "Connecting…"
                        Task { @MainActor in
                            defer { busy = false }
                            do {
                                let films = try await configuration.fetch()
                                imported(films)
                                profileChanged(configuration)
                                status = "Connected. Received \(films.count) titles. Automatic refresh enabled."
                            } catch { status = error.localizedDescription }
                        }
                    }.disabled(busy || endpoint.isEmpty)
                    Text("Only save a catalogue you are authorised to access. Saved requests are repeated at launch and when you refresh.").font(.footnote)
                    if savedProfile != nil {
                        Button("Disable automatic refresh", role: .destructive) { profileChanged(nil); status = "Automatic refresh disabled." }.disabled(busy)
                    }
                    Button("Fetch catalogue once") {
                        busy = true; status = "Connecting…"
                        let address = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
                        Task { @MainActor in
                            defer { busy = false }
                            do { let response = try await ProviderAPI.fetch(address: address, method: method, parameters: parameters, path: responsePath); let films = try decodeResponse(response); imported(films); status = "Imported \(films.count) titles." }
                            catch { status = error.localizedDescription }
                        }
                    }.disabled(busy || endpoint.isEmpty)
                    if busy { ProgressView() }
                    if !status.isEmpty { Text(status).font(.footnote) }
                }
                Section("Response mapping") { Text("Optional JSON object mapping CineFlow fields to source field paths. IDs may be strings or integers; kind must be Movie or TV (or set movieValue and tvValue). Playback URL is optional. Use the same provider hostname when validating and importing."); TextEditor(text: $mapping).frame(minHeight: 100); TextEditor(text: $sample).frame(minHeight: 120); Button("Validate pasted sample") { do { let extracted = try ProviderAPI.extract(Data(sample.utf8), path: responsePath); let films = try decodeResponse(extracted); status = "Validated \(films.count) titles locally; nothing imported." } catch { status = error.localizedDescription } } }.disabled(busy); Section("Offline testing") { Button("Load sample catalogue") { do { imported(try ProviderFixture.load()); status = "Sample titles imported (not live content)." } catch { status = error.localizedDescription } } }; Section("Compatibility") { Text("Configure an authorised HTTPS endpoint, request method, string parameters and nested response path. The extracted list must match CineFlow’s Film schema. No verified RoChoice field mapping or authentication contract is available.") }
            }.onAppear {
                if let saved = savedProfile {
                    endpoint = saved.address; method = ProviderAPI.Method(rawValue: saved.method) ?? .get
                    parameters = saved.parameters; responsePath = saved.responsePath; mapping = saved.mapping
                    roChoiceMapping = saved.roChoiceMapping; catalogueKind = saved.kind
                }
            }.navigationTitle("Catalogue").toolbar { Button("Done") { dismiss() }.disabled(busy) }
        }
    }
}
