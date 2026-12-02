import Foundation
import QuartzCore
import UIKit

/// Owns the Lichii core: one-time setup, starting and stopping a game, and the numbers the UI
/// shows. The core's lichii_run() blocks, so games run on their own thread.
@MainActor
final class Emulator: ObservableObject {
    enum State: Equatable {
        case idle
        /// The game screen is up and waiting for its Metal surface before the core starts.
        case starting(Game)
        case running(Game)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var isPaused = false
    @Published private(set) var initialized = false
    @Published private(set) var keysLoaded = false
    @Published private(set) var jitEnabled = false
    @Published private(set) var stats = LichiiPerfStats(game_fps: 0, frametime_ms: 0, emulation_speed: 0)
    @Published var message: String?

    let hasTXM = lichii_device_has_txm()

    private var statsTimer: Timer?
    private var pausedForBackground = false
    private var gameAccess: Game.Access?

    // MARK: Folders (all visible in the Files app under "On My iPhone > Lichii")

    static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    static let gamesFolder = documents.appendingPathComponent("games", isDirectory: true)
    static let keysFolder = documents.appendingPathComponent("keys", isDirectory: true)

    // MARK: Setup

    func initialize() {
        guard !initialized else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.gamesFolder, withIntermediateDirectories: true)
        try? fm.createDirectory(at: Self.keysFolder, withIntermediateDirectories: true)
        copyEditableSwitches()

        // On TXM devices the core asks the debugger for executable memory instead of mapping it.
        if hasTXM {
            setenv("LICHII_JIT_TXM", "1", 1)
        }

        let result = lichii_initialize(Self.documents.path, Bundle.main.bundlePath)
        initialized = result == LICHII_OK
        if !initialized {
            message = "The emulator core did not start (error \(result.rawValue))."
        }
        keysLoaded = lichii_reload_keys()
        refreshJIT()
    }

    /// Puts a copy of the shipped nx2_switches.txt in Documents, where it can be edited in Files.
    /// The core reads that copy after the bundled one, so edits win.
    private func copyEditableSwitches() {
        let target = Self.documents.appendingPathComponent("nx2_switches.txt")
        guard !FileManager.default.fileExists(atPath: target.path),
              let shipped = Bundle.main.url(forResource: "nx2_switches", withExtension: "txt") else { return }
        try? FileManager.default.copyItem(at: shipped, to: target)
    }

    func reloadKeys() {
        keysLoaded = lichii_reload_keys()
    }

    func refreshJIT() {
        jitEnabled = lichii_jit_enabled()
    }

    // MARK: Running a game

    func launch(_ game: Game) {
        refreshJIT()
        guard state == .idle else { return }
        guard initialized else {
            message = "The emulator core is not ready."
            return
        }
        guard keysLoaded else {
            message = "Add prod.keys (and title.keys) first: use Import Keys, or copy them into the keys folder in Files."
            return
        }
        guard jitEnabled else {
            message = "JIT is off. Tap Enable JIT, let StikDebug attach, then come back and start the game."
            return
        }
        state = .starting(game)
    }

    /// Called by the game screen once its CAMetalLayer has a size. Starts the core the first time.
    func surfaceReady(_ layer: CAMetalLayer, width: UInt32, height: UInt32) {
        lichii_set_surface(Unmanaged.passUnretained(layer).toOpaque(), width, height)
        guard case let .starting(game) = state else { return }
        state = .running(game)
        start(game)
    }

    private func start(_ game: Game) {
        gameAccess = game.beginAccess()
        UIApplication.shared.isIdleTimerDisabled = true
        isPaused = false
        let path = game.url.path
        let donate = Settings.donateMemory
        let donateBytes = UInt64(Settings.donatedGigabytes) << 30

        let emulator = self // lives as long as the app
        let thread = Thread {
            if donate {
                RamDonor.prepare(bytes: donateBytes)
            }
            let result = lichii_run(path)
            RamDonor.teardown()
            Task { @MainActor in emulator.finished(result) }
        }
        thread.name = "Lichii emulation"
        thread.stackSize = 16 << 20
        thread.qualityOfService = .userInteractive
        thread.start()

        // Scheduled on the main run loop, so the callback runs on the main actor.
        statsTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated {
                guard case .running = emulator.state, !emulator.isPaused else { return }
                emulator.stats = lichii_get_perf_stats()
            }
        }
    }

    private func finished(_ result: LichiiResult) {
        statsTimer?.invalidate()
        statsTimer = nil
        gameAccess = nil
        UIApplication.shared.isIdleTimerDisabled = false
        lichii_set_surface(nil, 0, 0)
        state = .idle
        isPaused = false
        if result != LICHII_OK {
            message = Self.describe(result)
        }
    }

    func stop() {
        switch state {
        case .running:
            lichii_stop()
        case .starting:
            state = .idle
        case .idle:
            break
        }
    }

    func togglePause() {
        guard case .running = state else { return }
        if isPaused {
            lichii_resume()
        } else {
            lichii_pause()
        }
        isPaused = lichii_is_paused()
    }

    /// iOS kills apps that use the GPU in the background, so pause while away.
    func enteredBackground() {
        guard case .running = state, !isPaused else { return }
        lichii_pause()
        isPaused = true
        pausedForBackground = true
    }

    func becameActive() {
        refreshJIT()
        reloadKeys()
        guard pausedForBackground else { return }
        pausedForBackground = false
        lichii_resume()
        isPaused = false
    }

    private static func describe(_ result: LichiiResult) -> String {
        switch result {
        case LICHII_ERROR_GET_LOADER:
            return "The game file could not be opened, or its format isn't supported."
        case LICHII_ERROR_SYSTEM_MODE:
            return "Firmware files are missing. Install firmware into the nand folder."
        case LICHII_ERROR_LOADER:
            return "The game failed to load. Check that your keys match the game's firmware."
        case LICHII_ERROR_VIDEO_CORE:
            return "Graphics failed to start (MoltenVK/Vulkan)."
        default:
            return "The game stopped with error \(result.rawValue)."
        }
    }
}
