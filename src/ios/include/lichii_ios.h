// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

// C interface between the Swift app and the Lichii core on iOS. All strings are UTF-8 paths.
// Threading: lichii_run() blocks until emulation ends, so call it from a dedicated thread.
// Everything else may be called from the main thread while it runs.

#pragma once

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    LICHII_OK = 0,
    LICHII_ERROR_NOT_INITIALIZED = 1,
    LICHII_ERROR_GET_LOADER = 2,
    LICHII_ERROR_SYSTEM_MODE = 3,
    LICHII_ERROR_LOADER = 4,
    LICHII_ERROR_VIDEO_CORE = 5,
    LICHII_ERROR_NO_SURFACE = 6,
    LICHII_ERROR_OTHER = 7,
} LichiiResult;

typedef enum {
    LICHII_BUTTON_A, LICHII_BUTTON_B, LICHII_BUTTON_X, LICHII_BUTTON_Y,
    LICHII_BUTTON_STICK_L, LICHII_BUTTON_STICK_R,
    LICHII_BUTTON_L, LICHII_BUTTON_R, LICHII_BUTTON_ZL, LICHII_BUTTON_ZR,
    LICHII_BUTTON_PLUS, LICHII_BUTTON_MINUS,
    LICHII_BUTTON_LEFT, LICHII_BUTTON_UP, LICHII_BUTTON_RIGHT, LICHII_BUTTON_DOWN,
    LICHII_BUTTON_SL, LICHII_BUTTON_SR, LICHII_BUTTON_HOME, LICHII_BUTTON_CAPTURE,
} LichiiButton;

typedef struct {
    double game_fps;
    double frametime_ms;
    double emulation_speed; // 1.0 = full speed
} LichiiPerfStats;

/// JIT: the app must have JIT before lichii_run() (CS_DEBUGGED set via StikDebug). On TXM
/// devices (every A20, so every iPhone Duo) set LICHII_JIT_TXM=1 in the environment before
/// lichii_initialize(): code memory then comes from the debugger through the StikDebug universal
/// script, and the debugger must stay attached while games run.

/// Hands the core memory sourced from the app's RAM-donor helper processes. It backs the start
/// of guest memory for the next lichii_run(). Keep it mapped while the process lives; pass
/// NULL/0 to withdraw it before releasing it.
void lichii_offer_donated_memory(void* base, uint64_t size);

/// One-time setup. data_dir is where Lichii keeps keys/, nand/, shader caches and logs
/// (the app's Documents folder). bundle_dir is the .app folder, used for shipped defaults.
/// Loads nx2_switches.txt (bundle first, then data_dir; data_dir wins) and applies the
/// device defaults before any settings are read.
LichiiResult lichii_initialize(const char* data_dir, const char* bundle_dir);

/// Re-reads prod.keys / title.keys from data_dir/keys. Returns true when keys are present.
bool lichii_reload_keys(void);

/// Sets the render target: a CAMetalLayer* (as void*) sized in pixels. Call again on resize
/// or rotation, and with NULL when the view goes away.
void lichii_set_surface(void* metal_layer, uint32_t width_px, uint32_t height_px);

/// Loads and runs a game (.nup, .nsp, .xci, .nca, .nro). Blocks until it stops.
LichiiResult lichii_run(const char* game_path);

void lichii_pause(void);
void lichii_resume(void);
void lichii_stop(void);
bool lichii_is_running(void);
bool lichii_is_paused(void);

LichiiPerfStats lichii_get_perf_stats(void);

/// Program id of a game file, or 0 when it cannot be read (no keys, unknown format).
uint64_t lichii_get_program_id(const char* game_path);

// Input. player is 0-based. Stick values are -1..1.
void lichii_set_button(int player, LichiiButton button, bool pressed);
void lichii_set_stick(int player, int stick /* 0 = left, 1 = right */, float x, float y);
void lichii_set_motion(int player, uint64_t delta_us, float gyro_x, float gyro_y, float gyro_z,
                       float accel_x, float accel_y, float accel_z);
// Touch coordinates are in surface pixels.
void lichii_touch_down(int id, float x, float y);
void lichii_touch_move(int id, float x, float y);
void lichii_touch_up(int id);

#ifdef __cplusplus
}
#endif
