import Foundation
import GameController

/// Bluetooth and MFi controllers (Switch Pro, Joy-Con pairs, Xbox, DualSense, Backbone...) as
/// player 1. Buttons map by position, the way Switch games expect: the right face button is A
/// on every controller, so an Xbox controller's B acts as the Switch's A.
@MainActor
final class ControllerManager: ObservableObject {
    @Published private(set) var isConnected = false
    @Published private(set) var name: String?

    init() {
        // queue: .main, so these run on the main actor.
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        GCController.startWirelessControllerDiscovery()
        refresh()
    }

    private func refresh() {
        let controller = GCController.controllers().first { $0.extendedGamepad != nil }
        isConnected = controller != nil
        name = controller?.vendorName
        guard let pad = controller?.extendedGamepad else { return }
        pad.valueChangedHandler = { pad, _ in
            Self.send(pad)
        }
    }

    private nonisolated static func send(_ pad: GCExtendedGamepad) {
        func set(_ button: LichiiButton, _ input: GCControllerButtonInput?) {
            lichii_set_button(0, button, input?.isPressed ?? false)
        }
        set(LICHII_BUTTON_A, pad.buttonB)   // east
        set(LICHII_BUTTON_B, pad.buttonA)   // south
        set(LICHII_BUTTON_X, pad.buttonY)   // north
        set(LICHII_BUTTON_Y, pad.buttonX)   // west
        set(LICHII_BUTTON_L, pad.leftShoulder)
        set(LICHII_BUTTON_R, pad.rightShoulder)
        set(LICHII_BUTTON_ZL, pad.leftTrigger)
        set(LICHII_BUTTON_ZR, pad.rightTrigger)
        set(LICHII_BUTTON_PLUS, pad.buttonMenu)
        set(LICHII_BUTTON_MINUS, pad.buttonOptions)
        set(LICHII_BUTTON_HOME, pad.buttonHome)
        set(LICHII_BUTTON_STICK_L, pad.leftThumbstickButton)
        set(LICHII_BUTTON_STICK_R, pad.rightThumbstickButton)
        set(LICHII_BUTTON_UP, pad.dpad.up)
        set(LICHII_BUTTON_DOWN, pad.dpad.down)
        set(LICHII_BUTTON_LEFT, pad.dpad.left)
        set(LICHII_BUTTON_RIGHT, pad.dpad.right)
        lichii_set_stick(0, 0, pad.leftThumbstick.xAxis.value, pad.leftThumbstick.yAxis.value)
        lichii_set_stick(0, 1, pad.rightThumbstick.xAxis.value, pad.rightThumbstick.yAxis.value)
    }
}
