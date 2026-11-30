import SwiftUI
import UIKit
import AVKit
import UniformTypeIdentifiers

@main struct CineFlowApp: App {
    var body: some Scene { WindowGroup { MainView().preferredColorScheme(.dark).tint(.mint) } }
}

struct MainView: View {
    @AppStorage("catalog") private var data = Data()
    @AppStorage("favorites") private var favoriteData = Data()
    @State private var films: [Film] = []
    @State private var favorites: Set<UUID> = []
    @State private var search = ""
    @State private var adding = false
    @State private var catalogSettings = false
    @AppStorage("providerURL") private var providerURL = ""
    @AppStorage("savedCatalogueProfile") private var savedProfileData = Data()
    @AppStorage("automaticStartupAPI") private var automaticStartupAPI = false
    @State private var connecting = false
    @State private var connectionStatus = ""
    @State private var connectionFailed = false
    private var savedProfile: CatalogueProfile? { try? JSONDecoder().decode(CatalogueProfile.self, from: savedProfileData) }
    @State private var selected: Film?
    @State private var resumedIDs: Set<UUID> = []
    var body: some View {
        TabView {
            NavigationStack { ScrollView { VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) { Text("CINEFLOW").font(.caption.bold()).tracking(4).foregroundStyle(.mint); Text("Your cinema.\nYour way.").font(.system(size: 38, weight: .bold)); Text("No ads. Just your media.").foregroundStyle(.secondary) }.frame(maxWidth: .infinity, alignment: .leading).padding(24).background(LinearGradient(colors: [.teal.opacity(0.45), .black], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 24))
                Button { adding = true } label: { Label("Add media", systemImage: "plus.circle.fill").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                Button { catalogSettings = true } label: { Label(savedProfile == nil ? "Connect catalogue" : "Catalogue settings", systemImage: "network").frame(maxWidth: .infinity) }.buttonStyle(.bordered).disabled(connecting)
                if connecting { ProgressView("Connecting to catalogue…") }
                if !connectionStatus.isEmpty {
                    Text(connectionStatus).font(.footnote).foregroundStyle(connectionFailed ? Color.orange : Color.secondary).textSelection(.enabled)
                    Button { UIPasteboard.general.string = connectionStatus } label: { Label("Copy connection report", systemImage: "doc.on.doc") }.font(.footnote)
                }
                Button { Task { await refreshCatalogue() } } label: { Label(savedProfile == nil ? "Check connection" : "Refresh catalogue", systemImage: "arrow.clockwise") }.disabled(connecting)
                if savedProfile == nil {
                    Text("The provider requires signed POST requests and returns opaque responses. Configure an authorised compatible catalogue in settings. The connection check only verifies reachability.").font(.footnote).foregroundStyle(.secondary)
                }
                let resumed = films.filter { resumedIDs.contains($0.id) }; if !resumed.isEmpty { Text("Continue watching").font(.title2.bold()); grid(resumed) }; Text("Recently added").font(.title2.bold()); grid(Array(films.reversed()))
            }.padding() }.refreshable { await refreshCatalogue() }.navigationTitle("Home").toolbar { Button { adding = true } label: { Image(systemName: "plus") } } }.tabItem { Label("Home", systemImage: "house.fill") }
            NavigationStack { ScrollView { grid(films.filter { $0.kind == "Movie" }).padding() }.navigationTitle("Movies") }.tabItem { Label("Movies", systemImage: "film") }
            NavigationStack { ScrollView { grid(films.filter { $0.kind == "TV" }).padding() }.navigationTitle("TV Shows") }.tabItem { Label("TV", systemImage: "tv") }
            NavigationStack { ScrollView { grid(films.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || $0.genre.localizedCaseInsensitiveContains(search) || ($0.providerMetadata?.cast?.localizedCaseInsensitiveContains(search) ?? false) || ($0.providerMetadata?.director?.localizedCaseInsensitiveContains(search) ?? false) }).padding() }.navigationTitle("Search").searchable(text: $search) }.tabItem { Label("Search", systemImage: "magnifyingglass") }
            NavigationStack { ScrollView { grid(films.filter { favorites.contains($0.id) }).padding() }.navigationTitle("Watchlist") }.tabItem { Label("Library", systemImage: "bookmark") }
        }.task { films = (try? JSONDecoder().decode([Film].self, from: data)) ?? []; favorites = (try? JSONDecoder().decode(Set<UUID>.self, from: favoriteData)) ?? []; refreshHistory(); if savedProfile != nil { await refreshCatalogue() } else { connectionFailed = true; connectionStatus = "The original API requires authenticated POST requests and an authorised response decoder. No compatible live catalogue is configured." } }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CineFlowPlaybackChanged"))) { _ in refreshHistory() }
        .sheet(isPresented: $catalogSettings) {
            CatalogueSettings(endpoint: $providerURL, savedProfile: savedProfile, imported: { incoming in mergeCatalogue(incoming) }, profileChanged: { profile in
                if let profile, let encoded = try? JSONEncoder().encode(profile) { savedProfileData = encoded; connectionStatus = "Catalogue saved. Automatic refresh is enabled." }
                else { savedProfileData = Data(); automaticStartupAPI = false; connectionStatus = "Automatic refresh disabled." }
                connectionFailed = false
            })
        }
        .sheet(isPresented: $adding) { AddMedia { film in films.append(film); save() } }
        .sheet(item: $selected) { film in TitleDetails(film: film, favorite: favorites.contains(film.id)) { if favorites.contains(film.id) { favorites.remove(film.id) } else { favorites.insert(film.id) }; save() } }
    }
    @MainActor func refreshCatalogue() async {
        guard !connecting else { return }
        connecting = true; connectionFailed = false; connectionStatus = "Contacting catalogue…"
        defer { connecting = false }
        guard let profile = savedProfile else {
            let result = await ProviderStartup.run()
            guard !Task.isCancelled, savedProfile == nil else { return }
            if !result.films.isEmpty { mergeCatalogue(result.films) }
            connectionFailed = result.failed
            connectionStatus = result.status
            return
        }
        do {
            let incoming = try await profile.fetch()
            guard !Task.isCancelled, savedProfile == profile else { return }
            mergeCatalogue(incoming)
            connectionStatus = incoming.isEmpty ? "Connected. The provider returned no titles." : "Connected. Received \(incoming.count) titles."
        } catch {
            guard !Task.isCancelled else { return }
            connectionFailed = true; connectionStatus = "Catalogue connection failed: \(error.localizedDescription)"
        }
    }
    func mergeCatalogue(_ incoming: [Film]) {
        var merged = [UUID: Film]()
        for film in films { merged[film.id] = film }
        for film in incoming {
            var updated = film
            if let previous = merged[film.id] {
                if updated.url == nil { updated.url = previous.url }
                if updated.episodes == nil { updated.episodes = previous.episodes }
                if updated.providerMetadata == nil { updated.providerMetadata = previous.providerMetadata }
                if updated.kind == "Unclassified" { updated.kind = previous.kind }
            }
            merged[film.id] = updated
        }
        var seen = Set<UUID>()
        films = (films + incoming).compactMap { item in seen.insert(item.id).inserted ? merged[item.id] : nil }
        save()
    }
    func refreshHistory() { resumedIDs = Set(films.filter { film in UserDefaults.standard.double(forKey: "resume." + film.id.uuidString) > 0 || (film.episodes ?? []).contains { UserDefaults.standard.double(forKey: "resume." + $0.id.uuidString) > 0 } }.map(\.id)) }
    func save() { refreshHistory(); if let encoded = try? JSONEncoder().encode(films) { data = encoded }; if let encoded = try? JSONEncoder().encode(favorites) { favoriteData = encoded } }
    @ViewBuilder func grid(_ items: [Film]) -> some View {
        if items.isEmpty { VStack(spacing: 12) { Image(systemName: "film.stack").font(.largeTitle); Text("Nothing here yet").font(.headline); Text("Check the API connection status on Home, or add media.").font(.subheadline) }.foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(40) }
        else { LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 16)], spacing: 20) { ForEach(items) { film in Button { selected = film } label: { VStack(alignment: .leading, spacing: 6) { Poster(film: film); Text(film.title).font(.headline).lineLimit(1); Text(film.genre).font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.plain) } } }
    }
}

struct AddMedia: View {
    @Environment(\.dismiss) var dismiss
    @State var title = ""
    @State var address = ""
    @State var genre = ""
    @State var kind = "Movie"
    @State var importing = false
    @State var error = ""
    var add: (Film) -> Void
    var body: some View { NavigationStack { Form { TextField("Title", text: $title); Picker("Type", selection: $kind) { Text("Movie").tag("Movie"); Text("TV").tag("TV") }; TextField("Genre", text: $genre); TextField("HTTPS video or HLS URL", text: $address).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled(); Button("Add from Files") { importing = true }; if !error.isEmpty { Text(error).foregroundStyle(.red) }; Button("Save URL") { guard let url = URL(string: address), url.scheme == "https", url.host != nil else { error = "Enter a valid HTTPS video URL."; return }; finish(url) }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }.navigationTitle("Add media").toolbar { Button("Cancel") { dismiss() } }.fileImporter(isPresented: $importing, allowedContentTypes: [.movie, .video]) { result in do { let source = try result.get(); let access = source.startAccessingSecurityScopedResource(); defer { if access { source.stopAccessingSecurityScopedResource() } }; let dir = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true); let target = dir.appendingPathComponent(UUID().uuidString).appendingPathExtension(source.pathExtension); try FileManager.default.copyItem(at: source, to: target); if title.isEmpty { title = source.deletingPathExtension().lastPathComponent }; finish(target) } catch { self.error = error.localizedDescription } } } }
    func finish(_ url: URL) { add(Film(title: title, kind: kind, genre: genre, url: url)); dismiss() }
}

struct PlayerScreen: View {
    @Environment(\.dismiss) var dismiss
    let film: Film
    @State var favorite: Bool
    var toggle: () -> Void
    @State private var player: AVPlayer?
    var body: some View { NavigationStack { VStack(alignment: .leading, spacing: 20) { if let player = player { VideoPlayer(player: player).aspectRatio(16/9, contentMode: .fit) }; Text(film.title).font(.largeTitle.bold()); Text(film.genre).foregroundStyle(.secondary); Button { favorite.toggle(); toggle() } label: { Label(favorite ? "Remove from watchlist" : "Add to watchlist", systemImage: favorite ? "bookmark.fill" : "bookmark") }.buttonStyle(.bordered); Spacer() }.padding().navigationTitle("Now playing").navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { dismiss() } } }.onAppear { guard let source = film.url else { return }; let url = source.isFileURL ? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(source.lastPathComponent) : source; player = AVPlayer(url: url) }.onDisappear { player?.pause(); player = nil } }
}
