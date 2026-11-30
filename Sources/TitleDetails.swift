import SwiftUI
import AVKit

struct Poster: View {
    let film: Film
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [.teal.opacity(0.6), .gray.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: film.kind == "TV" ? "tv" : "film").font(.largeTitle)
            if let url = film.artwork, url.scheme == "https" {
                CachedArtwork(url: url)
            }
        }.frame(maxWidth: .infinity).aspectRatio(2.0/3.0, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct TitleDetails: View {
    @Environment(\.dismiss) private var dismiss
    let film: Film
    @State var favorite: Bool
    var toggle: () -> Void
    @State private var playing: Film?
    @State private var season: Int? = nil
    var seasons: [Int] { Array(Set((film.episodes ?? []).map(\.season))).sorted() }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Poster(film: film).frame(width: 170).frame(maxWidth: .infinity)
                    Text(film.title).font(.largeTitle.bold())
                    Text([film.kind, film.year.map(String.init) ?? "", film.genre].filter { !$0.isEmpty }.joined(separator: " • ")).foregroundStyle(.secondary)
                    if let synopsis = film.synopsis { Text(synopsis) }
                    if let metadata = film.providerMetadata {
                        VStack(alignment: .leading, spacing: 8) {
                            if let cast = metadata.cast { Text("Cast: " + cast) }
                            if let director = metadata.director { Text("Director: " + director) }
                            if let region = metadata.region { Text("Region: " + region) }
                            if let score = metadata.score { Text("Rating: " + score) }
                            if let total = metadata.episodeTotal, total > 0 { Text("Reported episodes: " + String(total)) }
                        }.font(.subheadline).foregroundStyle(.secondary)
                    }
                    if seasons.isEmpty && film.url != nil { Button { playing = film } label: { Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent) }
                    if seasons.isEmpty && film.url == nil { Label("Playback not available yet", systemImage: "info.circle").foregroundStyle(.secondary) }
                    Button { favorite.toggle(); toggle() } label: { Label(favorite ? "Remove from watchlist" : "Add to watchlist", systemImage: favorite ? "bookmark.fill" : "bookmark") }.buttonStyle(.bordered)
                    if !seasons.isEmpty {
                        Text("Episodes").font(.title2.bold())
                        Picker("Season", selection: $season) { ForEach(seasons, id: \.self) { number in Text("Season \(number)").tag(Optional(number)) } }.pickerStyle(.menu)
                        ForEach((film.episodes ?? []).filter { $0.season == (season ?? seasons.first) }.sorted { $0.number < $1.number }) { episode in
                            Button { playing = Film(id: episode.id, title: episode.title, kind: "TV", genre: film.genre, url: episode.url) } label: { HStack { Image(systemName: "play.circle").font(.title); Text("\(episode.number). \(episode.title)"); Spacer() } }.buttonStyle(.plain).disabled(episode.url == nil).padding(.vertical, 10)
                        }
                    }
                }.padding()
            }.navigationTitle("Details").navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { dismiss() } }
        }.onAppear { season = seasons.first }.sheet(item: $playing) { item in PlaybackOnly(film: item) }
    }
}

struct PlaybackOnly: View {
    @Environment(\.dismiss) private var dismiss
    let film: Film
    @State private var player: AVPlayer?
    @State private var observer: Any?
    var progressKey: String { "resume." + film.id.uuidString }
    var body: some View {
        NavigationStack { VStack { if let player { VideoPlayer(player: player) }; Text(film.title).font(.headline).padding() }.toolbar { Button("Done") { dismiss() } } }
            .onAppear { guard let source = film.url else { return }; let url = source.isFileURL ? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(source.lastPathComponent) : source; let instance = AVPlayer(url: url); player = instance; let saved = UserDefaults.standard.double(forKey: progressKey); if saved > 0 { instance.seek(to: CMTime(seconds: saved, preferredTimescale: 600)) }; observer = instance.addPeriodicTimeObserver(forInterval: CMTime(seconds: 5, preferredTimescale: 600), queue: .main) { time in if time.seconds.isFinite && time.seconds > 0 { UserDefaults.standard.set(time.seconds, forKey: progressKey) } } }
            .onDisappear { if let player { player.pause(); if let observer { player.removeTimeObserver(observer) }; let seconds = player.currentTime().seconds; if seconds.isFinite && seconds > 0 { UserDefaults.standard.set(seconds, forKey: progressKey) } }; observer = nil; player = nil; NotificationCenter.default.post(name: Notification.Name("CineFlowPlaybackChanged"), object: nil) }
    }
}
