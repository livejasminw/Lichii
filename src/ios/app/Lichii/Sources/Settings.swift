import SwiftUI

/// User settings, stored in UserDefaults. Views bind the same keys with @AppStorage; this is for
/// code outside views (the emulation thread reads some of these).
enum Settings {
    private static let defaults: [String: Any] = [
        "donateMemory": true,
        "donatedGigabytes": 6,
        "killDonorsAfterMapping": true,
        "showPerformance": true,
        "showTouchControls": true,
        "touchControlsOpacity": 0.55,
    ]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: defaults)
    }

    static var donateMemory: Bool { UserDefaults.standard.bool(forKey: "donateMemory") }
    static var donatedGigabytes: Int { UserDefaults.standard.integer(forKey: "donatedGigabytes") }
    static var killDonorsAfterMapping: Bool { UserDefaults.standard.bool(forKey: "killDonorsAfterMapping") }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("donateMemory") private var donateMemory = true
    @AppStorage("donatedGigabytes") private var donatedGigabytes = 6
    @AppStorage("killDonorsAfterMapping") private var killDonorsAfterMapping = true
    @AppStorage("showPerformance") private var showPerformance = true
    @AppStorage("showTouchControls") private var showTouchControls = true
    @AppStorage("touchControlsOpacity") private var touchControlsOpacity = 0.55

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Borrow memory from helpers", isOn: $donateMemory)
                    Stepper("Up to \(donatedGigabytes) GB", value: $donatedGigabytes, in: 1...10)
                        .disabled(!donateMemory)
                    Toggle("Stop helpers once memory is mapped", isOn: $killDonorsAfterMapping)
                        .disabled(!donateMemory)
                } header: {
                    Text("Memory")
                } footer: {
                    Text("Switch 2 games expect up to 12 GB. Helper processes each allocate memory under their own limit and share it with Lichii, so games get more than one app is allowed. Stopping the helpers after mapping keeps iOS from closing them mid-game.")
                }

                Section("On screen") {
                    Toggle("Performance overlay", isOn: $showPerformance)
                    Toggle("Touch controls", isOn: $showTouchControls)
                    VStack(alignment: .leading) {
                        Text("Touch control opacity")
                        Slider(value: $touchControlsOpacity, in: 0.15...1)
                    }
                    .disabled(!showTouchControls)
                }

                Section {
                    LabeledContent("Device memory", value: ByteCountFormatter.string(
                        fromByteCount: Int64(lichii_physical_memory()), countStyle: .memory))
                    LabeledContent("TXM", value: lichii_device_has_txm() ? "Yes (debugger JIT)" : "No")
                } header: {
                    Text("Device")
                } footer: {
                    Text("Advanced emulator switches live in nx2_switches.txt in Lichii's folder in Files. Edits there apply the next time Lichii starts.")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
