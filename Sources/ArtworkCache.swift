import SwiftUI
import UIKit

@MainActor final class ArtworkCache {
    static let shared = ArtworkCache()
    private let images = NSCache<NSURL, UIImage>()
    private let session: URLSession
    private init() {
        images.totalCostLimit = 48 * 1024 * 1024
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 8 * 1024 * 1024, diskCapacity: 96 * 1024 * 1024, diskPath: "CineFlowArtwork")
        config.timeoutIntervalForRequest = 15
        session = URLSession(configuration: config)
    }
    func load(_ url: URL) async -> UIImage? {
        guard url.scheme == "https", url.host != nil else { return nil }
        if let image = images.object(forKey: url as NSURL) { return image }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), data.count <= 12 * 1024 * 1024, let image = UIImage(data: data), !Task.isCancelled else { return nil }
            let cost = Int(image.size.width * image.scale * image.size.height * image.scale * 4)
            images.setObject(image, forKey: url as NSURL, cost: cost)
            return image
        } catch { return nil }
    }
}

struct CachedArtwork: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFill() } else { Color.clear } }
            .task(id: url) { image = nil; let loaded = await ArtworkCache.shared.load(url); if !Task.isCancelled { image = loaded } }
    }
}
