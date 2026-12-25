#include "SMCAdapter.h"
#include <IOKit/IOKitLib.h>
#include <stdint.h>
#include <string.h>

typedef struct { uint8_t major, minor, build, reserved; uint16_t release; } SMCVersion;
typedef struct { uint16_t version, length; uint32_t cpu, gpu, mem; } SMCPLimit;
typedef struct { uint32_t size, type; uint8_t attributes; } SMCKeyInfo;
typedef struct {
    uint32_t key;
    SMCVersion version;
    SMCPLimit limit;
    SMCKeyInfo info;
    uint8_t result, status, command;
    uint32_t data32;
    uint8_t bytes[32];
} SMCParam;
_Static_assert(sizeof(SMCParam) == 80, "AppleSMC expects an 80-byte struct");

enum { kSelector = 2, kRead = 5, kWrite = 6, kInfo = 9 };
static const uint32_t kCHIE = 'C' << 24 | 'H' << 16 | 'I' << 8 | 'E';
static const uint8_t kCut = 0x08, kConnected = 0x00;

static bool call(io_connect_t c, uint8_t command, uint8_t byte, SMCParam *out) {
    SMCParam in;
    memset(&in, 0, sizeof in);
    in.key = kCHIE;
    in.command = command;
    in.info.size = command == kInfo ? 0 : 1;
    in.bytes[0] = byte;
    size_t size = sizeof *out;
    memset(out, 0, sizeof *out);
    return IOConnectCallStructMethod(c, kSelector, &in, sizeof in, out, &size) == KERN_SUCCESS
        && out->result == 0;
}

static io_connect_t open_smc(void) {
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return IO_OBJECT_NULL;
    io_connect_t c = IO_OBJECT_NULL;
    kern_return_t r = IOServiceOpen(service, mach_task_self(), 0, &c);
    IOObjectRelease(service);
    if (r != KERN_SUCCESS) return IO_OBJECT_NULL;
    SMCParam out;
    if (!call(c, kInfo, 0, &out) || out.info.size != 1) {
        IOServiceClose(c);
        return IO_OBJECT_NULL;
    }
    return c;
}

int cl_adapter_read_cut(void) {
    io_connect_t c = open_smc();
    if (!c) return -1;
    SMCParam out;
    bool ok = call(c, kRead, 0, &out);
    IOServiceClose(c);
    return ok ? out.bytes[0] != kConnected : -1;
}

bool cl_adapter_set_cut(bool cut) {
    io_connect_t c = open_smc();
    if (!c) return false;
    SMCParam out;
    bool ok = call(c, kWrite, cut ? kCut : kConnected, &out);
    IOServiceClose(c);
    return ok && cl_adapter_read_cut() == (cut ? 1 : 0);
}
