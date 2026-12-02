# SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
# SPDX-License-Identifier: GPL-3.0-or-later

# Core library for the iOS app. The Swift app links this and calls include/lichii_ios.h.
add_library(lichii_ios STATIC
    include/lichii_ios.h
    emu_window_ios.cpp
    emu_window_ios.h
    ios_switches.cpp
    ios_switches.h
    lichii_ios.cpp
    lichii_ios_session.h
)

target_include_directories(lichii_ios
    PUBLIC  ${CMAKE_CURRENT_SOURCE_DIR}/include
    PRIVATE ${PROJECT_SOURCE_DIR}/src)

target_link_libraries(lichii_ios PRIVATE
    audio_core common core frontend_common hid_core input_common video_core
    ${PLATFORM_LIBRARIES})

install(FILES ${PROJECT_SOURCE_DIR}/dist/ios/nx2_switches.txt DESTINATION ios)
