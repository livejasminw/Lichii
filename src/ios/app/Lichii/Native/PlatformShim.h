// Small checks Swift can't do directly: the iOS SDK has no IOKit or csops headers.

#pragma once

#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

/// True once a debugger (StikDebug) has marked this process CS_DEBUGGED, which is what lets it
/// create executable memory for the JIT.
bool lichii_jit_enabled(void);

/// True on devices with the Trusted Execution Monitor (every A15 or newer on iOS 26, so every
/// iPhone Duo). There, executable memory has to come from the debugger itself.
bool lichii_device_has_txm(void);

/// Physical RAM in bytes.
unsigned long long lichii_physical_memory(void);

#ifdef __cplusplus
}
#endif
