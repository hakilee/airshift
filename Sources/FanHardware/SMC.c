#include "FanHardware.h"
#include <IOKit/IOKitLib.h>
#include <math.h>
#include <os/log.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

// User-client wire format; sizes and offsets are part of the AppleSMC ABI.
typedef struct {
    uint32_t key;
    struct { uint8_t major, minor, build, reserved; uint16_t release; } version;
    struct { uint16_t version, length; uint32_t cpu, gpu, memory; } limits;
    struct { uint32_t size, type; uint8_t attributes; } info;
    uint8_t result, status, command;
    uint32_t data;
    uint8_t bytes[32];
} Packet;
_Static_assert(sizeof(Packet) == 80 && offsetof(Packet, bytes) == 48, "AppleSMC packet ABI");

enum { READ_BYTES = 5, WRITE_BYTES = 6, KEY_INFO = 9, SMC_SELECTOR = 2 };
enum { FLOAT_KEY = 0x666c7420, BYTE_KEY = 0x75693820, FPE2_KEY = 0x66706532, SP78_KEY = 0x73703738 };

static uint32_t fourcc(const char *key) {
    const unsigned char *bytes = (const unsigned char *)key;
    return (uint32_t)bytes[0] << 24 | (uint32_t)bytes[1] << 16
        | (uint32_t)bytes[2] << 8 | bytes[3];
}

static bool call(io_connect_t connection, Packet *input, Packet *output) {
    size_t size = sizeof(*output);
    memset(output, 0, size);
    return IOConnectCallStructMethod(connection, SMC_SELECTOR, input, sizeof(*input), output, &size)
        == KERN_SUCCESS && size == sizeof(*output) && output->result == 0;
}

static bool read_key(io_connect_t connection, uint32_t key, Packet *value) {
    Packet input = {.key = key, .command = KEY_INFO}, info;
    if (!call(connection, &input, &info) || info.info.size > sizeof(value->bytes)) return false;
    input.info.size = info.info.size;
    input.command = READ_BYTES;
    if (!call(connection, &input, value)) return false;
    value->info = info.info;
    return true;
}

static bool number(const Packet *value, float *out) {
    if (value->info.type == FLOAT_KEY && value->info.size == 4) {
        memcpy(out, value->bytes, sizeof(*out));
    } else if (value->info.type == FPE2_KEY && value->info.size == 2) {
        *out = (value->bytes[0] * 256 + value->bytes[1]) / 4.0f;
    } else if (value->info.type == SP78_KEY && value->info.size == 2) {
        *out = (int16_t)(value->bytes[0] * 256 + value->bytes[1]) / 256.0f;
    } else if (value->info.type == BYTE_KEY && value->info.size == 1) {
        *out = value->bytes[0];
    } else {
        return false;
    }
    return isfinite(*out);
}

static uint32_t fan_key(int index, char third, char fourth) {
    char key[4] = {'F', '0' + index, third, fourth};
    return fourcc(key);
}

static uint32_t mode_key(io_connect_t connection, int index, Packet *value) {
    uint32_t key = fan_key(index, 'M', 'd');
    if (read_key(connection, key, value) && value->info.type == BYTE_KEY && value->info.size == 1)
        return key;
    key = fan_key(index, 'm', 'd');
    if (read_key(connection, key, value) && value->info.type == BYTE_KEY && value->info.size == 1)
        return key;
    return 0;
}

uint32_t fan_open(void) {
    const char *services[] = {"AppleSMC", "AppleSMCKeysEndpoint"};
    for (int index = 0; index < 2; ++index) {
        io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(services[index]));
        if (!service) continue;
        io_connect_t connection = 0;
        kern_return_t status = IOServiceOpen(service, mach_task_self(), 0, &connection);
        IOObjectRelease(service);
        if (status == KERN_SUCCESS) return connection;
    }
    return 0;
}

void fan_close(uint32_t connection) {
    if (connection) IOServiceClose(connection);
}

int fan_count(uint32_t connection) {
    Packet value;
    float count;
    if (!connection || !read_key(connection, fourcc("FNum"), &value) || !number(&value, &count)
        || count < 0 || count > FAN_LIMIT) return -1;
    return (int)count;
}

int fan_read(uint32_t connection, int index, FanReading *fan) {
    Packet current, minimum, maximum, mode;
    if (index < 0 || index >= FAN_LIMIT
        || !read_key(connection, fan_key(index, 'A', 'c'), &current)
        || !read_key(connection, fan_key(index, 'M', 'n'), &minimum)
        || !read_key(connection, fan_key(index, 'M', 'x'), &maximum)
        || !number(&current, &fan->current) || !number(&minimum, &fan->minimum)
        || !number(&maximum, &fan->maximum) || fan->minimum < 0 || fan->maximum > 20000
        || fan->minimum >= fan->maximum || fan->current < 0 || fan->current > 20000) return 0;
    fan->mode = mode_key(connection, index, &mode) ? mode.bytes[0] : -1;
    fan->floorWritable = (minimum.info.attributes & 0x40) != 0;
    return 1;
}

int fan_temperature(uint32_t connection, const char *key, float *degrees) {
    Packet value;
    return strlen(key) == 4 && key[0] == 'T' && read_key(connection, fourcc(key), &value)
        && (value.info.type == FLOAT_KEY || value.info.type == SP78_KEY)
        && number(&value, degrees) && *degrees >= -10 && *degrees <= 125;
}

static bool write_number(io_connect_t connection, uint32_t key, float value) {
    Packet input = {.key = key, .command = KEY_INFO}, output;
    if (!call(connection, &input, &output) || !(output.info.attributes & 0x40)) return false;
    input.info.size = output.info.size;
    input.command = WRITE_BYTES;
    if (output.info.type == FLOAT_KEY && input.info.size == 4) {
        memcpy(input.bytes, &value, sizeof(value));
    } else if (output.info.type == FPE2_KEY && input.info.size == 2 && value < 16384) {
        uint16_t raw = (uint16_t)lroundf(value * 4);
        input.bytes[0] = raw >> 8;
        input.bytes[1] = raw & 255;
    } else if (output.info.type == BYTE_KEY && input.info.size == 1 && (value == 0 || value == 1)) {
        input.bytes[0] = (uint8_t)value;
    } else {
        return false;
    }
    size_t size = sizeof(output);
    memset(&output, 0, size);
    kern_return_t result = IOConnectCallStructMethod(
        connection, SMC_SELECTOR, &input, sizeof(input), &output, &size);
    if (result != KERN_SUCCESS || output.result != 0 || size != sizeof(output)) {
        os_log_error(OS_LOG_DEFAULT, "AirShift SMC write %{public}08x failed: IOKit %{public}08x, SMC %{public}02x",
                     key, result, output.result);
        return false;
    }

    // Firmware can acknowledge a write before its register reflects the new value.
    float actual;
    unsigned consecutive = 0;
    const unsigned required = input.info.size == 1 && value == 0 ? 5 : 1;
    for (unsigned attempt = 0; attempt < 20; ++attempt) {
        if (read_key(connection, key, &output)
            && number(&output, &actual) && fabsf(actual - value) < 1) {
            if (++consecutive == required) return true;
        } else {
            consecutive = 0;
        }
        usleep(40 * 1000);
    }
    os_log_error(OS_LOG_DEFAULT, "AirShift SMC write %{public}08x was not confirmed by readback", key);
    return false;
}

FanResult fan_apply(uint32_t connection, int index, FanRequest request, FanOwnership *owned) {
    if (index < 0 || index >= FAN_LIMIT) return FAN_UNAVAILABLE;
    Packet mode;
    uint32_t manual = mode_key(connection, index, &mode);
    uint32_t floor = fan_key(index, 'M', 'n');
    if (owned->mode && request.mode != owned->mode) {
        bool restored = owned->mode == FAN_FIXED
            ? manual && write_number(connection, manual, 0)
            : write_number(connection, floor, owned->baseline);
        if (!restored) return FAN_RESTORE_FAILED;
        owned->mode = FAN_AUTO;
    }
    if (request.mode == FAN_AUTO) return FAN_OK;

    FanReading reading;
    if (!manual || !fan_read(connection, index, &reading)) return FAN_UNAVAILABLE;
    if (!owned->mode && reading.mode != 0) return FAN_IN_USE;
    float baseline = owned->mode ? owned->baseline : reading.minimum;
    if (request.rpm < baseline || request.rpm > reading.maximum) return FAN_OUT_OF_RANGE;

    if (request.mode == FAN_MINIMUM) {
        if (!reading.floorWritable) return FAN_UNAVAILABLE;
        if (!owned->mode && fabsf(reading.minimum - request.rpm) < 1) return FAN_OK;
        owned->mode = FAN_MINIMUM;
        owned->baseline = baseline;
        if (fabsf(reading.minimum - request.rpm) < 1
            || write_number(connection, floor, request.rpm)) return FAN_OK;
    } else if (request.mode == FAN_FIXED) {
        uint32_t target = fan_key(index, 'T', 'g');
        Packet value;
        float previous;
        if (!read_key(connection, target, &value) || !(value.info.attributes & 0x40)
            || !number(&value, &previous)) return FAN_UNAVAILABLE;
        owned->mode = FAN_FIXED;
        owned->baseline = baseline;
        if (reading.mode == 1 && fabsf(previous - request.rpm) < 1) return FAN_OK;
        if ((reading.mode == 1 || write_number(connection, manual, 1))
            && write_number(connection, target, request.rpm)) return FAN_OK;
    } else {
        return FAN_UNAVAILABLE;
    }
    FanResult restore = fan_apply(connection, index, (FanRequest){FAN_AUTO, 0}, owned);
    return restore == FAN_OK ? FAN_REJECTED : restore;
}
