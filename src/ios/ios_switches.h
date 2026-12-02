// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <filesystem>

namespace IosSwitches {

/// Applies EDEN_NX2_* switches from nx2_switches.txt. The copy in the app bundle holds the
/// shipped iPhone defaults; the copy in data_dir (Documents, editable from the Files app)
/// overrides it line by line. Must run before the core reads any switch.
void Load(const std::filesystem::path& bundle_dir, const std::filesystem::path& data_dir);

} // namespace IosSwitches
