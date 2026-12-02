// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

#include "common/ios_donated_memory.h"

#include <algorithm>
#include <mutex>

#include <mach/mach.h>

#include "common/logging.h"

namespace Common::IosDonatedMemory {

namespace {
std::mutex g_mutex;
void* g_base = nullptr;
std::size_t g_size = 0;
} // namespace

void Offer(void* base, std::size_t size) {
    std::scoped_lock lock{g_mutex};
    g_base = base;
    g_size = base ? size : 0;
    LOG_INFO(Common_Memory, "Donated memory: {} MiB at {}", g_size >> 20, base);
}

std::size_t OverlayInto(void* target, std::size_t size) {
    std::scoped_lock lock{g_mutex};
    const std::size_t page_mask = vm_page_size - 1;
    const std::size_t length = std::min(g_size, size) & ~page_mask;
    if (!g_base || length == 0) {
        return 0;
    }
    // Share (not copy) the donor's memory object at the target address. The original mapping
    // stays, so a later session can overlay it again once this buffer is unmapped.
    vm_address_t destination = reinterpret_cast<vm_address_t>(target);
    vm_prot_t cur_prot = VM_PROT_NONE;
    vm_prot_t max_prot = VM_PROT_NONE;
    const kern_return_t kr =
        vm_remap(mach_task_self(), &destination, length, 0, VM_FLAGS_FIXED | VM_FLAGS_OVERWRITE,
                 mach_task_self(), reinterpret_cast<vm_address_t>(g_base), false, &cur_prot,
                 &max_prot, VM_INHERIT_SHARE);
    if (kr != KERN_SUCCESS) {
        LOG_WARNING(Common_Memory, "Could not map donated memory: {}", mach_error_string(kr));
        return 0;
    }
    LOG_INFO(Common_Memory, "Guest memory: first {} MiB of {} MiB backed by donated memory",
             length >> 20, size >> 20);
    return length;
}

} // namespace Common::IosDonatedMemory
