import Foundation

// Offline fixture contract is CineFlow's own, not a verified RoChoice response.
enum ProviderFixture {
    static func load() throws -> [Film] {
        let sample = """
        [{"id":"10000000-0000-4000-8000-000000000001","title":"Sample nature film","kind":"Movie","genre":"Demo","url":"https://example.invalid/demo.m3u8","year":2026,"synopsis":"Offline catalogue example. Replace the placeholder URL with media you have permission to use."},{"id":"10000000-0000-4000-8000-000000000002","title":"Sample series","kind":"TV","genre":"Demo","url":"https://example.invalid/demo.m3u8","episodes":[{"id":"20000000-0000-4000-8000-000000000001","season":1,"number":1,"title":"Sample episode","url":"https://example.invalid/episode.m3u8"},{"id":"20000000-0000-4000-8000-000000000002","season":2,"number":1,"title":"Sample second season","url":"https://example.invalid/episode2.m3u8"}]}]
        """
        return try CatalogueClient.decode(Data(sample.utf8))
    }
}
