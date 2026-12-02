import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var emulator: Emulator
    @EnvironmentObject private var library: GameLibrary
    @EnvironmentObject private var controllers: ControllerManager

    private enum Importer { case games, keys }
    @State private var importKind = Importer.games
    @State private var showImporter = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            List {
                statusSection
                gamesSection
            }
            .navigationTitle("Lichii")
            .toolbar { toolbar }
            .refreshable { library.refresh() }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.item],
                      allowsMultipleSelection: true) { result in
            handleImport(result)
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .fullScreenCover(isPresented: Binding(get: { emulator.state != .idle }, set: { _ in })) {
            EmulationView()
                .environmentObject(emulator)
                .environmentObject(controllers)
        }
        .alert("Lichii", isPresented: Binding(get: { emulator.message != nil },
                                              set: { if !$0 { emulator.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(emulator.message ?? "")
        }
    }

    // MARK: Sections

    private var statusSection: some View {
        Section {
            StatusRow(title: "JIT", ok: emulator.jitEnabled,
                      detail: emulator.jitEnabled ? "Enabled" : "Off") {
                if !emulator.jitEnabled {
                    Button("Enable JIT") { requestJIT() }
                        .buttonStyle(.borderedProminent)
                }
            }
            StatusRow(title: "Keys", ok: emulator.keysLoaded,
                      detail: emulator.keysLoaded ? "Loaded" : "Missing") {
                if !emulator.keysLoaded {
                    Button("Import") { openImporter(.keys) }
                        .buttonStyle(.bordered)
                }
            }
            StatusRow(title: "Controller", ok: controllers.isConnected,
                      detail: controllers.name ?? "Touch controls") { EmptyView() }
        } footer: {
            Text(emulator.hasTXM
                 ? "This device has TXM: StikDebug must stay connected while games run."
                 : "Enable JIT with StikDebug before starting a game.")
        }
    }

    @ViewBuilder
    private var gamesSection: some View {
        Section("Games") {
            if library.games.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No games yet").font(.headline)
                    Text("Tap Add Games to pick .nup, .nsp or .xci files from anywhere in Files (they aren't copied), or copy them into Lichii's games folder.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }
            ForEach(library.games) { game in
                Button {
                    emulator.launch(game)
                } label: {
                    GameRow(game: game)
                }
                .swipeActions {
                    if game.bookmark != nil {
                        Button("Remove", role: .destructive) { library.remove(game) }
                    }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { showSettings = true } label: { Image(systemName: "gearshape") }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Add Games", systemImage: "plus") { openImporter(.games) }
                Button("Import Keys", systemImage: "key") { openImporter(.keys) }
            } label: {
                Image(systemName: "plus.circle.fill")
            }
        }
    }

    // MARK: Actions

    private func requestJIT() {
        JIT.requestFromStikDebug { opened in
            if !opened {
                emulator.message = "StikDebug isn't installed, or couldn't be opened. Install StikDebug, pair it with this device, then try again."
            }
        }
    }

    private func openImporter(_ kind: Importer) {
        importKind = kind
        showImporter = true
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case let .success(urls) = result else { return }
        switch importKind {
        case .keys:
            let copied = library.importKeys(urls)
            emulator.reloadKeys()
            emulator.message = copied.isEmpty
                ? "No .keys files were picked."
                : "Imported \(copied.joined(separator: ", "))." + (emulator.keysLoaded ? "" : " The keys didn't load, so check they're valid.")
        case .games:
            library.add(pickedGames: urls)
        }
    }
}

private struct StatusRow<Accessory: View>: View {
    let title: String
    let ok: Bool
    let detail: String
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(ok ? .green : .orange)
            Text(title)
            Spacer()
            Text(detail).foregroundStyle(.secondary)
            accessory()
        }
    }
}

private struct GameRow: View {
    let game: Game

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8)
                .fill(.tint.opacity(0.15))
                .frame(width: 44, height: 44)
                .overlay(Text(game.format).font(.caption2.bold()).foregroundStyle(.tint))
            VStack(alignment: .leading, spacing: 2) {
                Text(game.name).font(.body).foregroundStyle(.primary).lineLimit(2)
                Text(game.size).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "play.fill").foregroundStyle(.tint)
        }
        .padding(.vertical, 4)
    }
}
