#include "PlatformShim.h"

#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach.h>
#include <sys/sysctl.h>
#include <unistd.h>

// Not in the iOS SDK headers, but exported by libSystem and IOKit.framework.
extern int csops(pid_t pid, unsigned int ops, void* useraddr, size_t usersize);
typedef mach_port_t io_object_t;
typedef io_object_t io_registry_entry_t;
extern io_registry_entry_t IORegistryEntryFromPath(mach_port_t main_port, const char* path);
extern CFTypeRef IORegistryEntryCreateCFProperty(io_registry_entry_t entry, CFStringRef key,
                                                 CFAllocatorRef allocator, uint32_t options);
extern kern_return_t IOObjectRelease(io_object_t object);

#define CS_OPS_STATUS 0
#define CS_DEBUGGED 0x10000000

bool lichii_jit_enabled(void) {
    uint32_t flags = 0;
    if (csops(getpid(), CS_OPS_STATUS, &flags, sizeof(flags)) != 0) {
        return false;
    }
    return (flags & CS_DEBUGGED) != 0;
}

bool lichii_device_has_txm(void) {
    // The boot loader lists TXM's memory in the device tree when the monitor is present.
    io_registry_entry_t entry = IORegistryEntryFromPath(MACH_PORT_NULL, "IODeviceTree:/chosen/memory-map");
    if (entry == MACH_PORT_NULL) {
        return false;
    }
    CFTypeRef txm = IORegistryEntryCreateCFProperty(entry, CFSTR("TXM"), kCFAllocatorDefault, 0);
    IOObjectRelease(entry);
    if (txm) {
        CFRelease(txm);
        return true;
    }
    return false;
}

unsigned long long lichii_physical_memory(void) {
    unsigned long long bytes = 0;
    size_t size = sizeof(bytes);
    sysctlbyname("hw.memsize", &bytes, &size, NULL, 0);
    return bytes;
}
