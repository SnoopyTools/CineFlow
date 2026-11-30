import Foundation
func check(_ condition: Bool, _ name: String) { if !condition { fatalError(name) }; print("PASS: \(name)") }
let get = try ProviderAPI.request(address: "https://example.invalid/api", method: .get, parameters: "{\"q\":\"a & b\"}")
check(URLComponents(url: get.url!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value == "a & b", "GET parameter encoding")
let post = try ProviderAPI.request(address: "https://example.invalid/api", method: .postJSON, parameters: "{\"q\":\"abc\"}")
check(post.httpMethod == "POST" && post.value(forHTTPHeaderField: "Content-Type") == "application/json", "JSON request")
let form = try ProviderAPI.request(address: "https://example.invalid/api", method: .postForm, parameters: "{\"q\":\"a+b & c\"}")
check(String(data: form.httpBody!, encoding: .utf8) == "q=a%2Bb%20%26%20c", "form encoding")
let sample = Data("{\"data\":{\"items\":[{\"title\":\"Demo\"}]}}".utf8)
let extracted = try ProviderAPI.extract(sample, path: "data.items")
check(String(data: extracted, encoding: .utf8) == "[{\"title\":\"Demo\"}]", "nested response extraction")
check((try? ProviderAPI.extract(sample, path: "data.missing")) == nil, "missing path rejected")
check((try? ProviderAPI.request(address: "http://example.invalid", method: .get, parameters: "{}")) == nil, "HTTP rejected")
check((try? ProviderAPI.request(address: "https://example.invalid", method: .get, parameters: "[]")) == nil, "invalid parameters rejected")
let mapping = """
{"id":"key","title":"name","kind":"category","url":"media.link"}
"""
let row = """
[{"key":"10000000-0000-4000-8000-000000000001","name":"Demo","category":"Movie","media":{"link":"https://example.invalid/a.m3u8"}}]
"""
let mapped = try ResponseMapper.map(Data(row.utf8), mapping: mapping)
let mappedRows = try JSONSerialization.jsonObject(with: mapped) as! [[String: Any]]
check(mappedRows.first?["title"] as? String == "Demo", "mapped nested provider fields")
check((try? ResponseMapper.map(Data(row.utf8), mapping: "{}")) == nil, "incomplete mapping rejected")
check((try? ResponseMapper.map(Data("[{}]".utf8), mapping: mapping)) == nil, "missing source fields rejected")
check((try? ResponseMapper.map(Data(row.replacingOccurrences(of: "Movie", with: "Unknown").utf8), mapping: mapping)) == nil, "unknown category rejected")
check(RoChoiceEndpoint.allCases.count == 12, "12 verified API paths")
check(RoChoiceEndpoint.channels.address == "https://rochoice.a5p4y7.com/api/channel/get_list", "channel endpoint")
check(RoChoiceEndpoint.titleDetails.address.hasSuffix("/api/vod/info_new"), "detail endpoint separate from catalogue")
check(RoChoiceEndpoint.allCases.allSatisfy { !$0.rawValue.contains("/ad/") && !$0.rawValue.contains("/log/") }, "no advertising endpoints")
let minimalMapping = """
{"id":"key","title":"name","kind":"type","movieValue":"1","tvValue":"2"}
"""
let minimal = Data("""
[{"key":42,"name":"Catalogue only","type":1},{"key":"series-7","name":"Series","type":2}]
""".utf8)
let firstImport = try CatalogueClient.decode(ResponseMapper.map(minimal, mapping: minimalMapping, namespace: "example.invalid"))
let secondImport = try CatalogueClient.decode(ResponseMapper.map(minimal, mapping: minimalMapping, namespace: "example.invalid"))
let otherImport = try CatalogueClient.decode(ResponseMapper.map(minimal, mapping: minimalMapping, namespace: "other.invalid"))
check(firstImport.count == 2 && firstImport.allSatisfy { $0.url == nil }, "catalogue does not require streams")
check(firstImport[0].providerID == "42" && firstImport[1].providerID == "series-7", "integer and string IDs retained")
check(firstImport.map(\.id) == secondImport.map(\.id), "stable reimport IDs")
check(firstImport[0].id != otherImport[0].id, "non UUID IDs scoped by provider")
check(firstImport.map(\.kind) == ["Movie", "TV"], "numeric type mapping")
check((try? ResponseMapper.map(Data("[{\"key\":true,\"name\":\"Demo\",\"type\":1}]".utf8), mapping: minimalMapping)) == nil, "boolean ID rejected")
check((try? ResponseMapper.map(Data("[{\"key\":42.5,\"name\":\"Demo\",\"type\":1}]".utf8), mapping: minimalMapping)) == nil, "fractional ID rejected")
let duplicate = Data("[{\"key\":42,\"name\":\"One\",\"type\":1},{\"key\":\"42\",\"name\":\"Two\",\"type\":1}]".utf8)
check((try? ResponseMapper.map(duplicate, mapping: minimalMapping)) == nil, "duplicate ID rejected")
let legacy = try CatalogueClient.decode(mapped)
check(legacy[0].id.uuidString == "10000000-0000-4000-8000-000000000001" && legacy[0].url != nil, "existing UUID and URL preserved")
check((try? ResponseMapper.map(Data(row.replacingOccurrences(of: "https://", with: "http://").utf8), mapping: mapping)) == nil, "insecure mapped video rejected")
let episodeSample = Data("""
[{"id":"10000000-0000-4000-8000-000000000001","title":"Series","kind":"TV","genre":"Demo","episodes":[{"id":"20000000-0000-4000-8000-000000000001","season":1,"number":1,"title":"Episode"}]}]
""".utf8)
let episodeFilms = try CatalogueClient.decode(episodeSample)
check(episodeFilms[0].episodes?.first?.url == nil, "episode metadata without stream accepted")
let roundtrip = try JSONDecoder().decode([Film].self, from: JSONEncoder().encode(firstImport))
check(roundtrip == firstImport, "metadata round trip")

let rcSample = Data("""
{"data":{"vod_list":[{"vod_id":123,"vod_name":"Sample title","vod_pic_url":"https://example.invalid/poster.jpg","vod_year":"2025","vod_blurb":"Example synopsis","vod_tag":"Drama"},{"vod_id":"series-A","vod_name":"Sample series","vod_year":2024}]}}
""".utf8)
let rcFilms = try RoChoiceCatalogue.decode(rcSample, kind: "Movie", namespace: "example.invalid")
check(rcFilms.count == 2 && rcFilms[0].providerID == "123", "RoChoice nested list and numeric ID")
check(rcFilms[0].title == "Sample title" && rcFilms[0].year == 2025 && rcFilms[0].synopsis == "Example synopsis" && rcFilms[0].genre == "Drama", "RoChoice metadata fields")
check(rcFilms[0].artwork?.host == "example.invalid" && rcFilms.allSatisfy { $0.url == nil }, "RoChoice HTTPS artwork and metadata-only playback")
check(rcFilms[1].year == 2024 && rcFilms[1].providerID == "series-A", "RoChoice string ID and numeric year")
let rcArray = try ProviderAPI.extract(rcSample, path: "data.vod_list")
let rcTV = try RoChoiceCatalogue.decode(rcArray, kind: "TV", namespace: "example.invalid")
check(rcTV.map(\.id) == rcFilms.map(\.id) && rcTV.allSatisfy { $0.kind == "TV" }, "RoChoice direct array and explicit category")
check((try? RoChoiceCatalogue.decode(Data("{\"vod_list\":[{}]}".utf8), kind: "TV", namespace: "example.invalid")) == nil, "RoChoice malformed row rejected")
check((try? RoChoiceCatalogue.decode(Data("{\"a\":{\"vod_list\":[]},\"b\":{\"vod_list\":[]}}".utf8), kind: "TV", namespace: "example.invalid")) == nil, "RoChoice ambiguous response rejected")
check((try? RoChoiceCatalogue.decode(Data("[{\"vod_id\":1,\"vod_name\":\"A\"},{\"vod_id\":\"1\",\"vod_name\":\"B\"}]".utf8), kind: "Movie", namespace: "example.invalid")) == nil, "RoChoice duplicate identifier rejected")

let profile = CatalogueProfile(address: "https://example.invalid/catalogue", method: "GET", parameters: "{}", responsePath: "", mapping: "", roChoiceMapping: true, kind: "Movie")
try profile.validate()
let restoredProfile = try JSONDecoder().decode(CatalogueProfile.self, from: JSONEncoder().encode(profile))
check(restoredProfile == profile, "persist catalogue request configuration")
let profileFilms = try restoredProfile.decode(rcSample)
check(profileFilms.count == 2 && profileFilms[0].providerNamespace == "example.invalid", "saved profile decodes provider metadata")
var insecureProfile = profile
insecureProfile.address = "http://example.invalid/catalogue"
check((try? insecureProfile.validate()) == nil, "saved profile rejects insecure URL")
var wrongMethod = profile
wrongMethod.method = "UNKNOWN"
check((try? wrongMethod.validate()) == nil, "saved profile rejects unknown method")

let startupReply = ProviderStartup.Reply(status: 200, data: Data("{\"data\":[],\"token\":\"DO_NOT_DISPLAY\"}".utf8))
let startupSummary = ProviderStartup.summary(startupReply)
check(startupSummary.contains("HTTP 200") && startupSummary.contains("data") && !startupSummary.contains("DO_NOT_DISPLAY"), "startup status does not expose response values")
check(ProviderStartup.summary(.init(status: 403, data: Data("denied".utf8))).contains("HTTP 403 · unspecified · 6 bytes (plain text)"), "startup reports HTTP access refusal")
let uncategorised = try RoChoiceCatalogue.decode(rcSample, kind: "Unclassified", namespace: "example.invalid")
check(uncategorised.allSatisfy { $0.kind == "Unclassified" && $0.url == nil }, "startup catalogue does not guess category or playback")
let explicitKindSample = Data("[{\"vod_id\":1,\"vod_name\":\"Test\",\"kind\":\"TV\"}]".utf8)
let explicitlyClassified = try RoChoiceCatalogue.decode(explicitKindSample, kind: "Unclassified", namespace: "example.invalid")
check(explicitlyClassified.first?.kind == "TV", "startup preserves explicit category")

let htmlReply = ProviderStartup.Reply(status: 200, data: Data("<!DOCTYPE html><html><body>Private value</body></html>".utf8), mimeType: "text/html")
let htmlReport = ProviderStartup.summary(htmlReply)
check(htmlReport.contains("text/html") && htmlReport.contains("HTML page") && htmlReport.contains("bytes") && !htmlReport.contains("Private value"), "HTML response report without body disclosure")
check(ProviderStartup.bodyFormat(Data("<html>Access denied</html>".utf8)) == "HTML access or challenge page", "access page classified without bypass")
check(ProviderStartup.bodyFormat(Data()) == "empty body", "empty response classified")
check(ProviderStartup.bodyFormat(Data([0x1f, 0x8b, 0x08])) == "gzip bytes", "gzip signature classified")
check(ProviderStartup.bodyFormat(Data("<?xml version=\"1.0\"?><error/>".utf8)) == "XML document", "XML classified")
check(ProviderStartup.bodyFormat(Data("{broken".utf8)).contains("JSON-like"), "malformed JSON classified")
check(ProviderStartup.bodyFormat(Data("YWJjZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXo=".utf8)).contains("base64-like"), "possible base64 identified without decoding")

let multipart = try ProviderAPI.request(address: "https://example.invalid/api", method: .postMultipart, parameters: "{\"query\":\"demo\",\"optional\":\"\"}")
let multipartHeader = multipart.value(forHTTPHeaderField: "Content-Type") ?? ""
let multipartBoundary = multipartHeader.components(separatedBy: "boundary=").last ?? ""
let multipartBody = String(data: multipart.httpBody ?? Data(), encoding: .utf8) ?? ""
check(multipart.httpMethod == "POST" && multipartHeader.hasPrefix("multipart/form-data; boundary=") && !multipartBoundary.isEmpty, "multipart POST header")
check(multipartBody.contains("name=\"query\"\r\n\r\ndemo\r\n"), "multipart encodes text field")
check(multipartBody.contains("name=\"optional\"\r\n\r\n\r\n"), "multipart encodes empty field")
check(multipartBody.hasSuffix("--\(multipartBoundary)--\r\n"), "multipart closing boundary")
check((try? ProviderAPI.request(address: "https://example.invalid/api", method: .postMultipart, parameters: "{\"bad\\nname\":\"demo\"}")) == nil, "multipart rejects unsafe field name")
let encodedFixture = Data("{\"data\":{\"items\":[{\"title\":\"Demo\"}]}}".utf8).base64EncodedData()
let decodedFixture = try ProviderAPI.extract(encodedFixture, path: "data.items")
check(String(data: decodedFixture, encoding: .utf8) == "[{\"title\":\"Demo\"}]", "plain Base64 JSON transport")
check((try? ProviderAPI.extract(Data([1,2,3,4,5]).base64EncodedData(), path: "")) == nil, "opaque Base64 payload rejected")

let richSample = Data("""
[{"vod_id":"test-1","vod_name":"Synthetic example","vod_actor":"Example Actor","vod_director":"Example Director","vod_area":"UK","vod_douban_score":7.5,"vod_total":"12","vod_serial":"4","vod_isend":0,"type_id":9,"type_pid":"2","vod_pic":"https://example.invalid/poster.jpg"}]
""".utf8)
let richFilm = try RoChoiceCatalogue.decode(richSample, kind: "Unclassified", namespace: "example.invalid")[0]
check(richFilm.providerMetadata?.cast == "Example Actor" && richFilm.providerMetadata?.director == "Example Director" && richFilm.providerMetadata?.region == "UK", "extended cast and region metadata")
check(richFilm.providerMetadata?.score == "7.5" && richFilm.providerMetadata?.episodeTotal == 12, "numeric score and string episode total")
check(richFilm.providerMetadata?.categoryID == "9" && richFilm.providerMetadata?.parentCategoryID == "2" && richFilm.kind == "Unclassified", "raw category codes do not imply classification")
check(richFilm.providerMetadata?.completionCode == "0" && richFilm.providerMetadata?.seriesProgress == "4" && richFilm.episodes == nil && richFilm.url == nil, "series metadata does not fabricate episodes or streams")
check(richFilm.artwork?.host == "example.invalid", "alternate HTTPS poster field")
let badMeta = Data("[{\"vod_id\":1,\"vod_name\":\"Demo\",\"vod_total\":-1,\"vod_douban_score\":true,\"vod_actor\":\" \",\"vod_pic\":\"http://example.invalid/poster.jpg\"}]".utf8)
let badFilm = try RoChoiceCatalogue.decode(badMeta, kind: "Movie", namespace: "example.invalid")[0]
check(badFilm.providerMetadata == nil && badFilm.artwork == nil, "invalid optional fields ignored")
let savedRich = try JSONDecoder().decode(Film.self, from: JSONEncoder().encode(richFilm))
check(savedRich == richFilm, "extended metadata persistence")
check(episodeFilms[0].providerMetadata == nil, "legacy library without metadata decodes")
