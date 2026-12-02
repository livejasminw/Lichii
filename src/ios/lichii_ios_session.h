// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <atomic>
#include <condition_variable>
#include <memory>
#include <mutex>
#include <string>

#include "core/core.h"
#include "core/file_sys/registered_cache.h"
#include "core/file_sys/vfs/vfs_real.h"
#include "core/perf_stats.h"
#include "input_common/main.h"
#include "ios/emu_window_ios.h"

/// One emulation session for the iOS app, modelled on the Android EmulationSession.
class IosSession {
public:
    static IosSession& Instance();

    void InitializeSystem();
    void SetSurface(void* metal_layer, u32 width, u32 height);

    Core::SystemResultStatus Run(const std::string& path);
    void Pause();
    void Resume();
    void Stop();

    bool IsRunning() const {
        return m_is_running;
    }
    bool IsPaused() const {
        return m_is_paused;
    }

    Core::PerfStatsResults PerfStats();
    u64 ProgramId(const std::string& path);

    Core::System& System() {
        return m_system;
    }
    InputCommon::InputSubsystem& Input() {
        return m_input;
    }
    EmuWindow_iOS* Window() {
        return m_window.get();
    }

private:
    IosSession();

    Core::SystemResultStatus Load(const std::string& path);
    void Shutdown();
    void AddContainerToProvider(const std::string& path);

    Core::System m_system;
    InputCommon::InputSubsystem m_input;
    std::shared_ptr<FileSys::RealVfsFilesystem> m_vfs;
    std::unique_ptr<FileSys::ManualContentProvider> m_manual_provider;
    std::unique_ptr<EmuWindow_iOS> m_window;

    void* m_layer = nullptr;
    u32 m_width = 0;
    u32 m_height = 0;

    Core::SystemResultStatus m_load_result{Core::SystemResultStatus::ErrorNotInitialized};
    Core::PerfStatsResults m_perf_stats{};
    std::atomic<bool> m_is_running{false};
    std::atomic<bool> m_is_paused{false};
    std::mutex m_mutex;
    std::condition_variable_any m_cv;
};
