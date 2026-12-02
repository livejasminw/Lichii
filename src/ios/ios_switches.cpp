// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

#include "ios/ios_switches.h"

#include <cstdlib>
#include <map>
#include <string>

// Reuse the desktop parser; its launcher helpers are unused here.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-function"
#include "lichii/nx2_switches.h"
#pragma clang diagnostic pop

namespace IosSwitches {

void Load(const std::filesystem::path& bundle_dir, const std::filesystem::path& data_dir) {
    // Later files overwrite earlier entries, as on desktop.
    std::map<std::string, std::string> entries;
    ParseSwitchFile(bundle_dir / "nx2_switches.txt", entries);
    ParseSwitchFile(data_dir / "nx2_switches.txt", entries);

    for (const auto& [name, value] : entries) {
        if (!name.starts_with("EDEN_")) {
            continue;
        }
        setenv(name.c_str(), value.c_str(), 1);
    }
}

} // namespace IosSwitches
