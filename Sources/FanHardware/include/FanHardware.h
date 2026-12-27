#pragma once
#include <stdint.h>
#include <sys/types.h>

#define FAN_LIMIT 10

typedef struct {
    float current;
    float minimum;
    float maximum;
    int mode;
    int floorWritable;
} FanReading;

typedef enum {
    FAN_AUTO = 0, FAN_FIXED = 1, FAN_MINIMUM = 2
} FanMode;

typedef enum {
    FAN_OK = 0, FAN_UNAVAILABLE, FAN_IN_USE, FAN_OUT_OF_RANGE,
    FAN_REJECTED, FAN_RESTORE_FAILED, FAN_THERMAL_LIMIT
} FanResult;

typedef struct {
    int32_t mode;
    int32_t rpm;
} FanRequest;

typedef struct {
    FanRequest fans[FAN_LIMIT];
} FanFrame;

typedef struct {
    int32_t results[FAN_LIMIT];
} FanReply;

uint32_t fan_open(void);
void fan_close(uint32_t connection);
int fan_count(uint32_t connection);
int fan_read(uint32_t connection, int index, FanReading *fan);
int fan_temperature(uint32_t connection, const char *key, float *degrees);

typedef struct {
    int mode;
    float baseline;
} FanOwnership;
FanResult fan_apply(uint32_t connection, int index, FanRequest request, FanOwnership *owned);

int fan_listen(const char *path);
int fan_accept_root(int listener);
int fan_connect_owner(const char *path, uid_t owner);
int fan_read_exact(int fd, void *data, size_t size, int timeout_ms);
int fan_write_exact(int fd, const void *data, size_t size);
