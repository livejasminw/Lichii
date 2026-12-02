import SwiftUI
import UIKit

/// On-screen Switch controls for player 1. Each control has its own gesture, so several can be
/// held at once. Sized from the screen's short side so they fit both the Duo's folded and
/// unfolded displays.
struct TouchControls: View {
    var body: some View {
        GeometryReader { geo in
            let unit = min(geo.size.width, geo.size.height) / 7.5
            ZStack {
                // Shoulders
                VStack {
                    HStack {
                        VStack(spacing: unit * 0.15) {
                            PadButton(label: "ZL", button: LICHII_BUTTON_ZL, size: unit, shape: .pill)
                            PadButton(label: "L", button: LICHII_BUTTON_L, size: unit, shape: .pill)
                        }
                        Spacer()
                        VStack(spacing: unit * 0.15) {
                            PadButton(label: "ZR", button: LICHII_BUTTON_ZR, size: unit, shape: .pill)
                            PadButton(label: "R", button: LICHII_BUTTON_R, size: unit, shape: .pill)
                        }
                    }
                    Spacer()
                }
                .padding(.top, unit * 0.8)

                // Bottom: left stick + d-pad, minus/plus, face buttons + right stick
                VStack {
                    Spacer()
                    HStack(alignment: .bottom) {
                        VStack(spacing: unit * 0.3) {
                            Joystick(stick: 0, size: unit * 2.2)
                            DPad(unit: unit)
                        }
                        Spacer()
                        HStack(spacing: unit * 0.6) {
                            PadButton(label: "−", button: LICHII_BUTTON_MINUS, size: unit * 0.7)
                            PadButton(label: "+", button: LICHII_BUTTON_PLUS, size: unit * 0.7)
                        }
                        .padding(.bottom, unit * 0.2)
                        Spacer()
                        VStack(spacing: unit * 0.3) {
                            FaceButtons(unit: unit)
                            Joystick(stick: 1, size: unit * 2.2)
                        }
                    }
                }
                .padding(.bottom, unit * 0.3)
            }
            .padding(.horizontal, unit * 0.4)
        }
        .ignoresSafeArea(edges: .bottom)
    }
}

private struct FaceButtons: View {
    let unit: CGFloat
    var body: some View {
        let s = unit * 0.95
        VStack(spacing: 0) {
            PadButton(label: "X", button: LICHII_BUTTON_X, size: s)
            HStack(spacing: s) {
                PadButton(label: "Y", button: LICHII_BUTTON_Y, size: s)
                PadButton(label: "A", button: LICHII_BUTTON_A, size: s)
            }
            PadButton(label: "B", button: LICHII_BUTTON_B, size: s)
        }
    }
}

private struct DPad: View {
    let unit: CGFloat
    var body: some View {
        let s = unit * 0.85
        VStack(spacing: 0) {
            PadButton(label: "▲", button: LICHII_BUTTON_UP, size: s, shape: .square)
            HStack(spacing: s) {
                PadButton(label: "◀", button: LICHII_BUTTON_LEFT, size: s, shape: .square)
                PadButton(label: "▶", button: LICHII_BUTTON_RIGHT, size: s, shape: .square)
            }
            PadButton(label: "▼", button: LICHII_BUTTON_DOWN, size: s, shape: .square)
        }
    }
}

struct PadButton: View {
    enum Shape { case circle, pill, square }

    let label: String
    let button: LichiiButton
    let size: CGFloat
    var shape: Shape = .circle
    @State private var pressed = false

    var body: some View {
        let width = shape == .pill ? size * 1.8 : size
        let height = shape == .pill ? size * 0.75 : size
        Text(label)
            .font(.system(size: height * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: width, height: height)
            .background(background(width: width, height: height))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !pressed else { return }
                        pressed = true
                        lichii_set_button(0, button, true)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    .onEnded { _ in
                        pressed = false
                        lichii_set_button(0, button, false)
                    }
            )
    }

    @ViewBuilder
    private func background(width: CGFloat, height: CGFloat) -> some View {
        let fill = Color.white.opacity(pressed ? 0.45 : 0.18)
        switch shape {
        case .circle: Circle().fill(fill).overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 1.5))
        case .pill: Capsule().fill(fill).overlay(Capsule().stroke(.white.opacity(0.5), lineWidth: 1.5))
        case .square:
            RoundedRectangle(cornerRadius: height * 0.2).fill(fill)
                .overlay(RoundedRectangle(cornerRadius: height * 0.2).stroke(.white.opacity(0.5), lineWidth: 1.5))
        }
    }
}

/// Analog stick. Double-tap clicks it (L3 / R3).
struct Joystick: View {
    let stick: Int32
    let size: CGFloat
    @State private var offset = CGSize.zero

    var body: some View {
        let radius = size / 2
        ZStack {
            Circle().fill(.white.opacity(0.12))
                .overlay(Circle().stroke(.white.opacity(0.45), lineWidth: 1.5))
            Circle().fill(.white.opacity(0.4))
                .frame(width: size * 0.45, height: size * 0.45)
                .offset(offset)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    var dx = value.location.x - radius
                    var dy = value.location.y - radius
                    let length = (dx * dx + dy * dy).squareRoot()
                    if length > radius {
                        dx *= radius / length
                        dy *= radius / length
                    }
                    offset = CGSize(width: dx, height: dy)
                    // Switch sticks are +y up; screen coordinates are +y down.
                    lichii_set_stick(0, stick, Float(dx / radius), Float(-dy / radius))
                }
                .onEnded { _ in
                    offset = .zero
                    lichii_set_stick(0, stick, 0, 0)
                }
        )
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                let click = stick == 0 ? LICHII_BUTTON_STICK_L : LICHII_BUTTON_STICK_R
                lichii_set_button(0, click, true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    lichii_set_button(0, click, false)
                }
            }
        )
    }
}
