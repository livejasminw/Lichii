import SwiftUI

@main
struct LichiiApp: App {
    @StateObject private var emulator = Emulator()
    @StateObject private var library = GameLibrary()
    @StateObject private var controllers = ControllerManager()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Settings.registerDefaults()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(emulator)
                .environmentObject(library)
                .environmentObject(controllers)
                .task {
                    emulator.initialize()
                    library.refresh()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                emulator.becameActive()
                library.refresh()
            case .background:
                emulator.enteredBackground()
            default:
                break
            }
        }
    }
}
