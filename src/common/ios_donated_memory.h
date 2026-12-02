// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <cstddef>

namespace Common::IosDonatedMemory {

/// Registers memory the iOS app sourced from its helper processes (MeloNX-style RAM donors).
/// Pages in it count against the helpers' memory limits, not the app's. The app keeps it mapped
/// for as long as the process lives; call again with nullptr/0 to withdraw it.
void Offer(void* base, std::size_t size);

/// Maps the offered memory over the start of [target, target + size) and returns how many bytes
/// it covered (0 when nothing was offered or the remap failed). Guest memory is handed out from
/// the bottom up, so the front of the buffer is what games touch first.
std::size_t OverlayInto(void* target, std::size_t size);

} // namespace Common::IosDonatedMemory
