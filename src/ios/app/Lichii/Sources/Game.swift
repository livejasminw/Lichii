import Foundation
import UniformTypeIdentifiers

/// A game file: either in the app's own folders, or picked from elsewhere in Files and kept as a
/// bookmark so a 10+ GB dump doesn't have to be copied.
struct Game: Identifiable, Hashable {
    let url: URL
    let bookmark: Data?

    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
    var format: String { url.pathExtension.uppercased() }

    var size: String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    static let extensions: Set<String> = ["nup", "nsp", "xci", "nca", "nro", "nso"]

    /// Keeps a picked file readable while the core uses it.
    final class Access {
        private let url: URL
        private let started: Bool
        init(_ url: URL) {
            self.url = url
            started = url.startAccessingSecurityScopedResource()
        }
        deinit {
            if started { url.stopAccessingSecurityScopedResource() }
        }
    }

    func beginAccess() -> Access? {
        bookmark == nil ? nil : Access(url)
    }
}

/// The game list: files in Documents and Documents/games, plus games picked from elsewhere.
@MainActor
final class GameLibrary: ObservableObject {
    @Published private(set) var games: [Game] = []

    private let bookmarksKey = "pickedGameBookmarks"

    func refresh() {
        var found: [Game] = []
        let fm = FileManager.default
        for folder in [Emulator.documents, Emulator.gamesFolder] {
            let items = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
            found += items
                .filter { Game.extensions.contains($0.pathExtension.lowercased()) }
                .map { Game(url: $0, bookmark: nil) }
        }

        var keep: [Data] = []
        for data in storedBookmarks {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataOptions: [], bookmarkDataIsStale: &stale) else {
                continue
            }
            let fresh = stale ? ((try? Self.makeBookmark(url)) ?? data) : data
            keep.append(fresh)
            found.append(Game(url: url, bookmark: fresh))
        }
        storedBookmarks = keep

        games = found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Adds games picked in the file importer, without copying them.
    func add(pickedGames urls: [URL]) {
        var bookmarks = storedBookmarks
        for url in urls where Game.extensions.contains(url.pathExtension.lowercased()) {
            let started = url.startAccessingSecurityScopedResource()
            defer { if started { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Self.makeBookmark(url) {
                bookmarks.append(data)
            }
        }
        storedBookmarks = bookmarks
        refresh()
    }

    func remove(_ game: Game) {
        guard let bookmark = game.bookmark else { return }
        storedBookmarks.removeAll { $0 == bookmark }
        refresh()
    }

    /// Copies prod.keys / title.keys into Documents/keys. Returns the names copied.
    func importKeys(_ urls: [URL]) -> [String] {
        var copied: [String] = []
        for url in urls where url.pathExtension.lowercased() == "keys" {
            let started = url.startAccessingSecurityScopedResource()
            defer { if started { url.stopAccessingSecurityScopedResource() } }
            let target = Emulator.keysFolder.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: target)
            if (try? FileManager.default.copyItem(at: url, to: target)) != nil {
                copied.append(url.lastPathComponent)
            }
        }
        return copied
    }

    private var storedBookmarks: [Data] {
        get { UserDefaults.standard.array(forKey: bookmarksKey) as? [Data] ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: bookmarksKey) }
    }

    private static func makeBookmark(_ url: URL) throws -> Data {
        try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }
}
