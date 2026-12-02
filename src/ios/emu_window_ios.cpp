// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

#include "ios/emu_window_ios.h"

#include "common/logging.h"
#include "input_common/drivers/touch_screen.h"
#include "input_common/main.h"
#include "ios/lichii_ios_session.h"

EmuWindow_iOS::EmuWindow_iOS(void* metal_layer, u32 width, u32 height) {
    window_info.type = Core::Frontend::WindowSystemType::Cocoa;
    OnSurfaceChanged(metal_layer, width, height);
}

void EmuWindow_iOS::OnSurfaceChanged(void* metal_layer, u32 width, u32 height) {
    window_info.render_surface = metal_layer;
    if (!metal_layer || width == 0 || height == 0) {
        LOG_INFO(Frontend, "iOS surface cleared");
        return;
    }
    window_info.render_surface_scale = 1.0f;
    UpdateCurrentFramebufferLayout(width, height);
}

void EmuWindow_iOS::OnFrameDisplayed() {
    m_first_frame.store(true, std::memory_order_relaxed);
}

void EmuWindow_iOS::OnTouchPressed(int id, float x, float y) {
    const auto [tx, ty] = MapToTouchScreen(static_cast<u32>(x), static_cast<u32>(y));
    IosSession::Instance().Input().GetTouchScreen()->TouchPressed(tx, ty, id);
}

void EmuWindow_iOS::OnTouchMoved(int id, float x, float y) {
    const auto [tx, ty] = MapToTouchScreen(static_cast<u32>(x), static_cast<u32>(y));
    IosSession::Instance().Input().GetTouchScreen()->TouchMoved(tx, ty, id);
}

void EmuWindow_iOS::OnTouchReleased(int id) {
    IosSession::Instance().Input().GetTouchScreen()->TouchReleased(id);
}
