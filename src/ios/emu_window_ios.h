// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <atomic>
#include <memory>

#include "core/frontend/emu_window.h"
#include "core/frontend/graphics_context.h"

class GraphicsContext_iOS final : public Core::Frontend::GraphicsContext {};

/// Render window backed by a CAMetalLayer. MoltenVK turns the layer into a VkSurfaceKHR
/// through VK_EXT_metal_surface, which the Vulkan renderer already does for Cocoa.
class EmuWindow_iOS final : public Core::Frontend::EmuWindow {
public:
    EmuWindow_iOS(void* metal_layer, u32 width, u32 height);
    ~EmuWindow_iOS() override = default;

    void OnSurfaceChanged(void* metal_layer, u32 width, u32 height);
    void OnFrameDisplayed() override;

    void OnTouchPressed(int id, float x, float y);
    void OnTouchMoved(int id, float x, float y);
    void OnTouchReleased(int id);

    std::unique_ptr<Core::Frontend::GraphicsContext> CreateSharedContext() const override {
        return std::make_unique<GraphicsContext_iOS>();
    }
    bool IsShown() const override {
        return window_info.render_surface != nullptr;
    }

    bool HasPresentedFirstFrame() const {
        return m_first_frame.load(std::memory_order_relaxed);
    }

private:
    std::atomic<bool> m_first_frame{false};
};
