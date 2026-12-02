// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

#include "ios/include/lichii_ios.h"

#include <chrono>
#include <filesystem>

#include "common/fs/path_util.h"
#include "common/ios_donated_memory.h"
#include "common/logging.h"
#include "common/scope_exit.h"
#include "common/settings.h"
#include "core/cpu_manager.h"
#include "core/crypto/key_manager.h"
#include "core/file_sys/common_funcs.h"
#include "core/file_sys/content_archive.h"
#include "core/hle/service/am/applet_manager.h"
#include "core/hle/service/filesystem/filesystem.h"
#include "core/loader/loader.h"
#include "hid_core/hid_core.h"
#include "input_common/drivers/virtual_gamepad.h"
#include "ios/ios_switches.h"
#include "ios/lichii_ios_session.h"
#include "video_core/gpu.h"
#include "video_core/rasterizer_interface.h"
#include "video_core/renderer_base.h"

namespace {

/// Defaults for iPhone Duo (A20 Pro, 12 GB, 2670x1878 inner panel). Applied before the user's
/// config would be read, so anything the user sets later still wins.
void ApplyDeviceDefaults() {
    using namespace Settings;
    // Handheld mode: games choose their handheld (lower) internal resolution, which already
    // matches the panel. Scaling above 1x costs GPU time for detail the panel can't show.
    values.use_docked_mode.SetValue(ConsoleMode::Handheld);
    values.resolution_setup.SetValue(ResolutionSetup::Res1X);
    // Present on vblank; Mailbox burns battery redrawing frames the panel drops.
    values.vsync_mode.SetValue(VSyncMode::Fifo);
    values.use_asynchronous_shaders.SetValue(true);
    values.use_disk_shader_cache.SetValue(true);
    values.use_asynchronous_gpu_emulation.SetValue(true);
    values.use_multi_core.SetValue(true);
    values.gpu_accuracy.SetValue(GpuAccuracy::Low);
    values.nvdec_emulation.SetValue(NvdecEmulation::Gpu);
    // Switch 2 titles need the full 12 GB layout; the host side is sparse, see docs/iOS_PORT.md.
    values.memory_layout_mode.SetValue(MemoryLayout::Memory_12Gb);
}

LichiiResult ToResult(Core::SystemResultStatus status) {
    using S = Core::SystemResultStatus;
    switch (status) {
    case S::Success:
        return LICHII_OK;
    case S::ErrorNotInitialized:
        return LICHII_ERROR_NOT_INITIALIZED;
    case S::ErrorGetLoader:
        return LICHII_ERROR_GET_LOADER;
    case S::ErrorSystemFiles:
    case S::ErrorSharedFont:
        return LICHII_ERROR_SYSTEM_MODE;
    case S::ErrorVideoCore:
        return LICHII_ERROR_VIDEO_CORE;
    default:
        return static_cast<u32>(status) >= static_cast<u32>(S::ErrorLoader) ? LICHII_ERROR_LOADER
                                                                             : LICHII_ERROR_OTHER;
    }
}

bool g_initialized = false;

/// Player 1's input also drives the handheld controller (virtual gamepad port 8), because games
/// in handheld mode read that one instead of Player 1.
template <typename F>
void ForPlayerPorts(int player, F&& f) {
    constexpr std::size_t handheld_port = 8;
    f(static_cast<std::size_t>(player));
    if (player == 0) {
        f(handheld_port);
    }
}

} // namespace

IosSession& IosSession::Instance() {
    static IosSession session;
    return session;
}

IosSession::IosSession() {
    m_vfs = std::make_shared<FileSys::RealVfsFilesystem>();
}

void IosSession::InitializeSystem() {
    Common::Log::Initialize();
    Common::Log::Start();
    m_input.Initialize();

    m_system.SetFilesystem(m_vfs);
    m_manual_provider = std::make_unique<FileSys::ManualContentProvider>();
    m_system.SetContentProvider(std::make_unique<FileSys::ContentProviderUnion>());
    m_system.RegisterContentProvider(FileSys::ContentProviderUnionSlot::FrontendManual,
                                     m_manual_provider.get());
    m_system.GetFileSystemController().CreateFactories(*m_vfs);
}

void IosSession::SetSurface(void* metal_layer, u32 width, u32 height) {
    std::scoped_lock lock(m_mutex);
    m_layer = metal_layer;
    m_width = width;
    m_height = height;
    if (m_window) {
        m_window->OnSurfaceChanged(metal_layer, width, height);
    }
}

void IosSession::AddContainerToProvider(const std::string& path) {
    const auto file = m_vfs->OpenFile(path, FileSys::OpenMode::Read);
    if (!file || m_manual_provider->AddEntriesFromContainer(file)) {
        return;
    }
    const auto loader = Loader::GetLoader(m_system, file);
    if (!loader || loader->GetFileType() != Loader::FileType::NCA) {
        return;
    }
    u64 program_id = 0;
    if (loader->ReadProgramId(program_id) == Loader::ResultStatus::Success) {
        m_manual_provider->AddEntry(FileSys::TitleType::Application,
                                    FileSys::GetCRTypeFromNCAType(FileSys::NCA{file}.GetType()),
                                    program_id, file);
    }
}

Core::SystemResultStatus IosSession::Load(const std::string& path) {
    std::scoped_lock lock(m_mutex);
    if (!m_layer) {
        return Core::SystemResultStatus::ErrorVideoCore;
    }
    m_window = std::make_unique<EmuWindow_iOS>(m_layer, m_width, m_height);

    m_system.SetShuttingDown(false);
    m_system.ApplySettings();
    Settings::LogSettings();
    m_system.HIDCore().ReloadInputDevices();

    AddContainerToProvider(path);

    Service::AM::FrontendAppletParameters params{
        .applet_id = Service::AM::AppletId::Application,
        .launch_type = Service::AM::LaunchType::FrontendInitiated,
    };
    m_load_result = m_system.Load(*m_window, path, params);
    if (m_load_result != Core::SystemResultStatus::Success) {
        return m_load_result;
    }

    m_system.GPU().Start();
    m_system.GetCpuManager().OnGpuReady();
    m_system.RegisterExitCallback([this] { Stop(); });
    return Core::SystemResultStatus::Success;
}

Core::SystemResultStatus IosSession::Run(const std::string& path) {
    SCOPE_EXIT {
        Shutdown();
    };
    if (const auto result = Load(path); result != Core::SystemResultStatus::Success) {
        LOG_CRITICAL(Frontend, "Failed to load {}: {}", path, static_cast<u32>(result));
        return result;
    }
    m_is_running = true;
    m_is_paused = false;

    if (Settings::values.use_disk_shader_cache.GetValue()) {
        m_system.Renderer().ReadRasterizer()->LoadDiskResources(
            m_system.GetApplicationProcessProgramID(), std::stop_token{},
            [](VideoCore::LoadCallbackStage, std::size_t, std::size_t) {});
    }

    void(m_system.Run());

    std::unique_lock lock(m_mutex);
    m_cv.wait(lock, [this] { return !m_is_running.load(); });
    return Core::SystemResultStatus::Success;
}

void IosSession::Pause() {
    std::scoped_lock lock(m_mutex);
    if (m_is_running && !m_is_paused) {
        m_system.Pause();
        m_is_paused = true;
    }
}

void IosSession::Resume() {
    std::scoped_lock lock(m_mutex);
    if (m_is_running && m_is_paused) {
        m_system.Run();
        m_is_paused = false;
    }
}

void IosSession::Stop() {
    {
        std::scoped_lock lock(m_mutex);
        m_is_running = false;
    }
    m_cv.notify_all();
}

void IosSession::Shutdown() {
    std::scoped_lock lock(m_mutex);
    m_is_running = false;
    m_is_paused = false;
    m_system.HIDCore().UnloadInputDevices();
    if (m_load_result == Core::SystemResultStatus::Success) {
        m_system.DetachDebugger();
        m_system.ShutdownMainProcess();
    }
    m_load_result = Core::SystemResultStatus::ErrorNotInitialized;
    m_window.reset();
}

Core::PerfStatsResults IosSession::PerfStats() {
    std::scoped_lock lock(m_mutex);
    if (m_is_running) {
        m_perf_stats = m_system.GetAndResetPerfStats();
    }
    return m_perf_stats;
}

u64 IosSession::ProgramId(const std::string& path) {
    const auto file = m_vfs->OpenFile(path, FileSys::OpenMode::Read);
    if (!file) {
        return 0;
    }
    const auto loader = Loader::GetLoader(m_system, file);
    u64 program_id = 0;
    if (!loader || loader->ReadProgramId(program_id) != Loader::ResultStatus::Success) {
        return 0;
    }
    return program_id;
}

// ---- C interface ----

extern "C" {

LichiiResult lichii_initialize(const char* data_dir, const char* bundle_dir) {
    if (g_initialized) {
        return LICHII_OK;
    }
    if (!data_dir || !bundle_dir) {
        return LICHII_ERROR_OTHER;
    }
    // Environment switches must be in place before anything reads them.
    IosSwitches::Load(bundle_dir, data_dir);
    Common::FS::SetAppDirectory(data_dir);
    ApplyDeviceDefaults();
    IosSession::Instance().InitializeSystem();
    Core::Crypto::KeyManager::Instance().ReloadKeys();
    g_initialized = true;
    return LICHII_OK;
}

void lichii_offer_donated_memory(void* base, uint64_t size) {
    Common::IosDonatedMemory::Offer(base, static_cast<std::size_t>(size));
}

bool lichii_reload_keys(void) {
    auto& keys = Core::Crypto::KeyManager::Instance();
    keys.ReloadKeys();
    return keys.AreKeysLoaded();
}

void lichii_set_surface(void* metal_layer, uint32_t width_px, uint32_t height_px) {
    IosSession::Instance().SetSurface(metal_layer, width_px, height_px);
}

LichiiResult lichii_run(const char* game_path) {
    if (!g_initialized) {
        return LICHII_ERROR_NOT_INITIALIZED;
    }
    if (!game_path || !*game_path) {
        return LICHII_ERROR_GET_LOADER;
    }
    return ToResult(IosSession::Instance().Run(game_path));
}

void lichii_pause(void) {
    IosSession::Instance().Pause();
}

void lichii_resume(void) {
    IosSession::Instance().Resume();
}

void lichii_stop(void) {
    IosSession::Instance().Stop();
}

bool lichii_is_running(void) {
    return IosSession::Instance().IsRunning();
}

bool lichii_is_paused(void) {
    return IosSession::Instance().IsPaused();
}

LichiiPerfStats lichii_get_perf_stats(void) {
    const auto stats = IosSession::Instance().PerfStats();
    return LichiiPerfStats{
        .game_fps = stats.average_game_fps,
        .frametime_ms = stats.frametime * 1000.0,
        .emulation_speed = stats.emulation_speed,
    };
}

uint64_t lichii_get_program_id(const char* game_path) {
    return game_path ? IosSession::Instance().ProgramId(game_path) : 0;
}

void lichii_set_button(int player, LichiiButton button, bool pressed) {
    auto* pad = IosSession::Instance().Input().GetVirtualGamepad();
    ForPlayerPorts(player, [&](std::size_t port) {
        pad->SetButtonState(port, static_cast<int>(button), pressed);
    });
}

void lichii_set_stick(int player, int stick, float x, float y) {
    auto* pad = IosSession::Instance().Input().GetVirtualGamepad();
    ForPlayerPorts(player, [&](std::size_t port) { pad->SetStickPosition(port, stick, x, y); });
}

void lichii_set_motion(int player, uint64_t delta_us, float gyro_x, float gyro_y, float gyro_z,
                       float accel_x, float accel_y, float accel_z) {
    auto* pad = IosSession::Instance().Input().GetVirtualGamepad();
    ForPlayerPorts(player, [&](std::size_t port) {
        pad->SetMotionState(port, delta_us, gyro_x, gyro_y, gyro_z, accel_x, accel_y, accel_z);
    });
}

void lichii_touch_down(int id, float x, float y) {
    if (auto* window = IosSession::Instance().Window()) {
        window->OnTouchPressed(id, x, y);
    }
}

void lichii_touch_move(int id, float x, float y) {
    if (auto* window = IosSession::Instance().Window()) {
        window->OnTouchMoved(id, x, y);
    }
}

void lichii_touch_up(int id) {
    if (auto* window = IosSession::Instance().Window()) {
        window->OnTouchReleased(id);
    }
}

} // extern "C"
