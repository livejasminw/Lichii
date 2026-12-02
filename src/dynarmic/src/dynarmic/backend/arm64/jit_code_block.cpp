// SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
// SPDX-License-Identifier: GPL-3.0-or-later

#include "dynarmic/backend/arm64/jit_code_block.h"

#include <new>

#ifdef LICHII_IOS
#    include <cstdlib>
#    include <csignal>
#    include <mutex>

#    include <libkern/OSCacheControl.h>
#    include <mach/mach.h>
#    include <sys/mman.h>
#    include <sys/ucontext.h>
#endif

namespace Dynarmic::Backend::Arm64 {

#ifdef LICHII_IOS
namespace {

// Set by the app before the core starts: "1" on TXM devices, where only the debugger can create
// executable mappings. The app knows this from IOKit (chosen/memory-map has a "TXM" key).
bool HasTxm() {
    static const bool txm = [] {
        const char* value = std::getenv("LICHII_JIT_TXM");
        return value != nullptr && value[0] == '1';
    }();
    return txm;
}

// Without a debugger attached, brk raises SIGTRAP in-process. Skip the brk and return 0 so the
// caller sees a failed request instead of the app dying.
void TrapHandler(int, siginfo_t*, void* context) {
    auto* uc = static_cast<ucontext_t*>(context);
    uc->uc_mcontext->__ss.__pc += 4;
    uc->uc_mcontext->__ss.__x[0] = 0;
}

// StikDebug universal script, command 1 (prepare region): x0 = address or 0 to allocate,
// x1 = size, x16 = command. The debugger allocates an RX region, prepares it for JIT, writes its
// address to x0 and steps past the brk.
__attribute__((noinline)) void* RequestDebuggerRegion(std::size_t size) {
    struct sigaction action{};
    struct sigaction previous{};
    action.sa_flags = SA_SIGINFO;
    action.sa_sigaction = TrapHandler;
    sigemptyset(&action.sa_mask);
    sigaction(SIGTRAP, &action, &previous);

    register std::uint64_t x0 asm("x0") = 0;
    register std::uint64_t x1 asm("x1") = size;
    register std::uint64_t x16 asm("x16") = 1;
    asm volatile("brk #0xf00d" : "+r"(x0) : "r"(x1), "r"(x16) : "memory");

    sigaction(SIGTRAP, &previous, nullptr);
    return reinterpret_cast<void*>(x0);
}

// Region requests go to the debugger one at a time.
std::mutex g_region_mutex;

}  // namespace

JitCodeBlock::JitCodeBlock(std::size_t size)
        : m_size{size} {
    std::scoped_lock lock{g_region_mutex};

    void* rx = nullptr;
    if (HasTxm()) {
        rx = RequestDebuggerRegion(size);
    } else {
        rx = mmap(nullptr, size, PROT_READ | PROT_EXEC, MAP_ANON | MAP_PRIVATE, -1, 0);
        if (rx == MAP_FAILED) {
            rx = nullptr;
        }
    }
    if (rx == nullptr) {
        // No JIT: the app checks CS_DEBUGGED before starting a game, so this is a bug or a
        // debugger that detached early.
        throw std::bad_alloc{};
    }

    vm_address_t rw = 0;
    vm_prot_t cur_prot = VM_PROT_NONE;
    vm_prot_t max_prot = VM_PROT_NONE;
    if (vm_remap(mach_task_self(), &rw, size, 0, VM_FLAGS_ANYWHERE, mach_task_self(),
                 reinterpret_cast<vm_address_t>(rx), false, &cur_prot, &max_prot,
                 VM_INHERIT_NONE) != KERN_SUCCESS ||
        vm_protect(mach_task_self(), rw, size, false, VM_PROT_READ | VM_PROT_WRITE) !=
            KERN_SUCCESS) {
        if (rw != 0) {
            munmap(reinterpret_cast<void*>(rw), size);
        }
        munmap(rx, size);
        throw std::bad_alloc{};
    }

    m_xmem = static_cast<std::uint32_t*>(rx);
    m_wmem = reinterpret_cast<std::uint32_t*>(rw);
}

JitCodeBlock::~JitCodeBlock() {
    munmap(m_wmem, m_size);
    munmap(m_xmem, m_size);
}

// The RW and RX views are separate mappings, so there is nothing to flip.
void JitCodeBlock::protect() {}
void JitCodeBlock::unprotect() {}

void JitCodeBlock::invalidate(std::uint32_t* xmem, std::size_t size) {
    sys_icache_invalidate(xmem, size);
}

void JitCodeBlock::invalidate_all() {
    sys_icache_invalidate(m_xmem, m_size);
}

#else

JitCodeBlock::JitCodeBlock(std::size_t size)
        : m_size{size}, m_block{std::make_unique<oaknut::CodeBlock>(size)} {
    m_xmem = m_block->ptr();
    m_wmem = m_block->ptr();
}

JitCodeBlock::~JitCodeBlock() = default;

void JitCodeBlock::protect() {
    m_block->protect();
}

void JitCodeBlock::unprotect() {
    m_block->unprotect();
}

void JitCodeBlock::invalidate(std::uint32_t* xmem, std::size_t size) {
    m_block->invalidate(xmem, size);
}

void JitCodeBlock::invalidate_all() {
    m_block->invalidate_all();
}

#endif

}  // namespace Dynarmic::Backend::Arm64
