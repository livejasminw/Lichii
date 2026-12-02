import Foundation

/// Borrows memory from the LichiiMemory helper extensions (MLXRamDonor, from MeloNX) and hands it
/// to the core as the start of guest memory. Adapted from MeloNX's RamDonor.swift (MIT).
/// Runs on the emulation thread, before and after lichii_run().
enum RamDonor {
    private static let mib: UInt64 = 1 << 20
    private static let lock = NSLock()
    private static var region: UnsafeMutableRawPointer?
    private(set) static var status = "Not used yet"

    private static var nativeError: String? {
        guard let raw = mlx_ram_donor_last_error() else { return nil }
        let text = String(cString: raw)
        return text.isEmpty ? nil : text
    }

    @discardableResult
    static func prepare(bytes: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard bytes > 0, region == nil else { return region != nil }
        guard mlx_ram_donor_is_available() else {
            status = "The memory helper is missing from this build"
            return false
        }

        mlx_ram_donor_set_kill_after_mapping(Settings.killDonorsAfterMapping)

        var granted: UInt64 = 0
        let minimum = min(bytes, 256 * mib)
        guard let mapped = mlx_ram_donor_acquire_up_to(bytes, minimum, &granted), granted > 0 else {
            status = "No helper memory: " + (nativeError ?? "none available")
            mlx_ram_donor_shutdown()
            NSLog("Lichii: %@", status)
            return false
        }

        region = mapped
        lichii_offer_donated_memory(mapped, granted)
        status = "Borrowed \(granted / mib) MB of \(bytes / mib) MB"
        NSLog("Lichii: %@", status)
        return true
    }

    static func teardown() {
        lock.lock()
        defer { lock.unlock() }
        guard let mapped = region else { return }
        lichii_offer_donated_memory(nil, 0)
        mlx_ram_donor_release(mapped)
        mlx_ram_donor_shutdown()
        region = nil
    }
}
