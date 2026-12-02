import SwiftUI
import UIKit

/// Full-screen game view: the Metal surface, touch controls, performance overlay and menu.
struct EmulationView: View {
    @EnvironmentObject private var emulator: Emulator
    @EnvironmentObject private var controllers: ControllerManager
    @AppStorage("showPerformance") private var showPerformance = true
    @AppStorage("showTouchControls") private var showTouchControls = true
    @AppStorage("touchControlsOpacity") private var touchControlsOpacity = 0.55
    @State private var controlsHidden = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            GameSurface { layer, width, height in
                emulator.surfaceReady(layer, width: width, height: height)
            }
            .ignoresSafeArea()

            if case .starting = emulator.state {
                ProgressView("Starting…").tint(.white).foregroundStyle(.white)
            }

            if showTouchControls, !controlsHidden, !controllers.isConnected {
                TouchControls()
                    .opacity(touchControlsOpacity)
            }

            VStack {
                HStack(alignment: .top) {
                    if showPerformance, case .running = emulator.state {
                        PerformanceOverlay(stats: emulator.stats, paused: emulator.isPaused)
                    }
                    Spacer()
                    gameMenu
                }
                Spacer()
            }
            .padding(8)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
    }

    private var gameMenu: some View {
        Menu {
            Button(emulator.isPaused ? "Resume" : "Pause",
                   systemImage: emulator.isPaused ? "play.fill" : "pause.fill") {
                emulator.togglePause()
            }
            Button(controlsHidden ? "Show touch controls" : "Hide touch controls",
                   systemImage: "gamecontroller") {
                controlsHidden.toggle()
            }
            Button("Stop game", systemImage: "stop.fill", role: .destructive) {
                emulator.stop()
            }
        } label: {
            Image(systemName: "ellipsis.circle.fill")
                .font(.title)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.white)
                .opacity(0.7)
        }
    }
}

struct PerformanceOverlay: View {
    let stats: LichiiPerfStats
    let paused: Bool

    var body: some View {
        Text(paused ? "Paused" :
                String(format: "%.0f FPS  %.1f ms  %.0f%%",
                       stats.game_fps, stats.frametime_ms, stats.emulation_speed * 100))
            .font(.caption.monospacedDigit().weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.black.opacity(0.5), in: Capsule())
    }
}

/// Hosts the CAMetalLayer the core renders into (Vulkan through MoltenVK), and forwards touches
/// on the picture to the emulated touch screen.
struct GameSurface: UIViewRepresentable {
    let onResize: @MainActor (CAMetalLayer, UInt32, UInt32) -> Void

    func makeUIView(context: Context) -> MetalLayerView {
        let view = MetalLayerView()
        view.onResize = onResize
        return view
    }

    func updateUIView(_ view: MetalLayerView, context: Context) {
        view.onResize = onResize
    }
}

final class MetalLayerView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metalLayer: CAMetalLayer { layer as! CAMetalLayer }
    var onResize: (@MainActor (CAMetalLayer, UInt32, UInt32) -> Void)?

    private var lastSize = CGSize.zero
    private var touchIDs: [ObjectIdentifier: Int] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isMultipleTouchEnabled = true
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.nativeScale ?? UIScreen.main.nativeScale
        metalLayer.contentsScale = scale
        let pixels = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        guard pixels.width > 0, pixels.height > 0, pixels != lastSize else { return }
        lastSize = pixels
        metalLayer.drawableSize = pixels
        onResize?(metalLayer, UInt32(pixels.width), UInt32(pixels.height))
    }

    // MARK: Touch screen

    private func pixelPoint(_ touch: UITouch) -> CGPoint {
        let point = touch.location(in: self)
        let scale = metalLayer.contentsScale
        return CGPoint(x: point.x * scale, y: point.y * scale)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = (0...).first { !touchIDs.values.contains($0) }!
            touchIDs[ObjectIdentifier(touch)] = id
            let p = pixelPoint(touch)
            lichii_touch_down(Int32(id), Float(p.x), Float(p.y))
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let id = touchIDs[ObjectIdentifier(touch)] else { continue }
            let p = pixelPoint(touch)
            lichii_touch_move(Int32(id), Float(p.x), Float(p.y))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let id = touchIDs.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            lichii_touch_up(Int32(id))
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}
