# Lichii on iOS

Status: work in progress on the `ios-port` branch. Target device: iPhone Duo
(A20 Pro, 2P+4E CPU, 7-core GPU, 12 GB RAM, 7.6" 2670x1878 inner display).

## Layout

| Piece | Where | Notes |
|---|---|---|
| Core library | `src/ios/` | Static library `lichii_ios` with a C API (`include/lichii_ios.h`), modelled on the Android JNI layer in `src/android/app/src/main/jni`. |
| Render surface | `src/ios/emu_window_ios.*` | Hands a `CAMetalLayer` to Vulkan through `WindowSystemType::Cocoa`; MoltenVK creates the surface with `VK_EXT_metal_surface`, the same path macOS uses. |
| NX2 switches | `src/ios/ios_switches.cpp` | Reads `nx2_switches.txt` from the app bundle (shipped defaults), then from `Documents/` (user copy, wins). Same file format as desktop. |
| iPhone Duo defaults | `dist/ios/nx2_switches.txt` | Bundled into the app. |
| Swift app | `src/ios/app/` (to do) | SwiftUI shell: game list from `Documents/games`, keys from `Documents/keys`, emulation view hosting the `CAMetalLayer`, touch controls, GameController input. |
| CI | `.github/workflows/ios.yml` | Builds the static library on a macOS runner with `CMAKE_SYSTEM_NAME=iOS`. App packaging is added once the Swift shell exists. |

## Build switches

`CMAKE_SYSTEM_NAME=iOS` sets `LICHII_IOS` and turns off pieces iOS can't use: Qt, the
eden-cli tool, dedicated rooms, libusb, OpenGL, the updater and Discord presence.
Hypervisor.framework is macOS only; the existing `HAS_HYPERVISOR` check keys on
`Darwin`, so iOS falls back to dynarmic.

## JIT (done in core, untested on device)

`dynarmic/backend/arm64/jit_code_block.*` replaces `oaknut::CodeBlock` for emitted code and
the arm64 spinlock. On iOS it maps one memory object twice: RX to run, RW to write
(`vm_remap` + `vm_protect`), so no page is ever writable and executable. The RX mapping comes
from:

- **TXM devices** (`LICHII_JIT_TXM=1`, set by the app; every A20): the debugger. The core runs
  `brk #0xf00d` with x16 = 1 (prepare region), x0 = 0, x1 = size. StikDebug's universal script
  allocates an RX region, prepares it, puts its address in x0 and steps past the brk. The
  debugger has to stay attached while games run, because each new code cache asks again.
  Without a debugger the brk raises SIGTRAP; a temporary handler skips it and returns 0.
- **Other devices:** `mmap(PROT_READ | PROT_EXEC)`, allowed once StikDebug has marked the
  process CS_DEBUGGED.

This follows MeloNX's `DualMappedJitAllocator` and `JIT26Breakpoint` (MIT). The spinlock now
allocates on first use instead of at static init, which runs before the debugger attaches.

## Memory (core side done, app side to do)

Switch 2 titles expect up to 12 GB of guest memory, more than iOS lets one app use. MeloNX 2.7
starts app extensions ("RAM donors", `NSExtension` with `com.apple.ar.viewer` as the extension
point). Each extension allocates purgeable memory under its own limit and shares it over
`xpc_shmem`. The app maps the chunks into one region.

- Core: `common/ios_donated_memory.*`. The app passes the region with
  `lichii_offer_donated_memory()`. On iOS, `HostMemory` allocates guest memory as one anonymous
  buffer and maps the donated region over its start (shared, `VM_INHERIT_SHARE`), so the pages
  games touch first are charged to the donors.
- App: port MeloNX's `MLXRamDonor.m`, `MLXRamDonorProtocol.h` and the `MeloNXRamDonor`
  extension target (MIT) into `src/ios/app/`.

## Fastmem

Off on iOS for now. dynarmic uses `exception_handler_generic.cpp`, and `HostMemory` skips the
fastmem arena. Faults would reach an attached debugger before any in-process handler, and TXM
devices keep the debugger attached. Revisit once the game runs: adding a fault-forwarding
command to the StikDebug script is one route.

## Still to do

1. Swift app shell: game list, emulation view (`CAMetalLayer`), touch and controller input, JIT
   enable flow (StikDebug URL scheme, CS_DEBUGGED check, TXM detection), RAM donor start.
2. `.ipa` packaging in `.github/workflows/ios.yml`, with bundle id `com.stossy11.MeloNX` so
   MeloNX's provisioning and memory entitlements carry over. Also include the
   `increased-memory-limit` and `extended-virtual-addressing` entitlements.
3. First device run on iPhone Duo, then tuning from real frame times.

## Tuning for iPhone Duo

See `dist/ios/nx2_switches.txt` and `ApplyDeviceDefaults()` in `src/ios/lichii_ios.cpp`:

- Render at 1x (handheld 1080p): the inner display is 1878 px tall, so higher scales cost
  GPU time for detail the panel can't show.
- Handheld console mode, so games pick their handheld (lower) internal resolution.
- Keep ASTC textures native: Apple GPUs decode ASTC in hardware, so the BC3 recompression
  desktop needs is wasted work here.
- FIFO vsync, async shaders and the disk shader cache on, to keep stutter down on
  first-time shader builds.
- GPU work split across threads (`EDEN_NX2_SPLIT=2`) and fence batching, as on desktop.
  With only two performance cores, guest CPU and GPU front-end threads compete; measure
  before raising thread counts.
