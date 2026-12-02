// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

#pragma once

#include <cstddef>
#include <cstdint>
#include <memory>

#include <oaknut/code_block.hpp>

namespace Dynarmic::Backend::Arm64 {

/// Executable memory for emitted code, addressed through two pointers: one to write through
/// and one to execute from. Pass both to oaknut::CodeGenerator(wptr(), xptr()).
///
/// Everywhere but iOS the two are the same oaknut::CodeBlock. On iOS (LICHII_IOS) the block is
/// one memory object mapped twice, RX and RW, because iOS 26 never lets a page be writable and
/// executable, nor flipped between the two. The RX mapping comes from mmap once a debugger has
/// marked the process CS_DEBUGGED, or, on TXM devices (A15 and later on iOS 26.6+, every A20),
/// from the debugger itself through the StikDebug universal script (brk #0xf00d, command 1).
/// The approach follows MeloNX's DualMappedJitAllocator (MIT, Ryujinx Team and contributors).
class JitCodeBlock {
public:
    explicit JitCodeBlock(std::size_t size);
    ~JitCodeBlock();

    JitCodeBlock(const JitCodeBlock&) = delete;
    JitCodeBlock& operator=(const JitCodeBlock&) = delete;

    /// Address code runs from. Entry points, branch targets and the exception handler use this.
    std::uint32_t* xptr() const {
        return m_xmem;
    }
    /// Address code is written through.
    std::uint32_t* wptr() const {
        return m_wmem;
    }
    std::size_t size() const {
        return m_size;
    }

    void protect();
    void unprotect();
    /// Takes an execute address.
    void invalidate(std::uint32_t* xmem, std::size_t size);
    void invalidate_all();

private:
    std::size_t m_size;
    std::uint32_t* m_xmem = nullptr;
    std::uint32_t* m_wmem = nullptr;
#ifndef LICHII_IOS
    std::unique_ptr<oaknut::CodeBlock> m_block;
#endif
};

}  // namespace Dynarmic::Backend::Arm64
