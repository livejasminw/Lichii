# SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
# SPDX-License-Identifier: GPL-3.0-or-later

# Core for the iOS app, built as LichiiCore.framework: one dynamic framework holding the whole
# emulator, so the Xcode app (src/ios/app) links and embeds a single file and calls the C API in
# include/lichii_ios.h. Every dependency is a static library and is linked in here.
add_library(lichii_ios SHARED
    include/lichii_ios.h
    emu_window_ios.cpp
    emu_window_ios.h
    ios_switches.cpp
    ios_switches.h
    lichii_ios.cpp
    lichii_ios_session.h
)

set_target_properties(lichii_ios PROPERTIES
    OUTPUT_NAME LichiiCore
    FRAMEWORK TRUE
    MACOSX_FRAMEWORK_IDENTIFIER dev.lichii.core
    MACOSX_FRAMEWORK_BUNDLE_VERSION 1
    MACOSX_FRAMEWORK_SHORT_VERSION_STRING 1.0
    PUBLIC_HEADER include/lichii_ios.h
    INSTALL_NAME_DIR "@rpath"
    BUILD_WITH_INSTALL_NAME_DIR ON)

target_include_directories(lichii_ios
    PUBLIC  ${CMAKE_CURRENT_SOURCE_DIR}/include
    PRIVATE ${PROJECT_SOURCE_DIR}/src)

target_link_libraries(lichii_ios PRIVATE
    audio_core common core frontend_common hid_core input_common video_core
    ${PLATFORM_LIBRARIES})

# Only the C API needs to be visible to the app; keeping the rest local lets the linker drop
# unused code and keeps symbol clashes with system libraries out.
target_link_options(lichii_ios PRIVATE
    "LINKER:-exported_symbols_list,${CMAKE_CURRENT_SOURCE_DIR}/exported_symbols.txt"
    "LINKER:-dead_strip")

install(FILES ${PROJECT_SOURCE_DIR}/dist/ios/nx2_switches.txt DESTINATION ios)
