#include "FanHardware.h"
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdbool.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

static int local_socket(const char *path, struct sockaddr_un *address) {
    size_t length = strlen(path);
    if (length == 0 || length >= sizeof(address->sun_path)) return -1;
    address->sun_family = AF_UNIX;
    memcpy(address->sun_path, path, length + 1);
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd >= 0 && fcntl(fd, F_SETFD, FD_CLOEXEC) == 0) return fd;
    if (fd >= 0) close(fd);
    return -1;
}

static bool verify_peer(int fd, uid_t expected) {
    uid_t uid;
    gid_t gid;
    int enabled = 1;
    return fd >= 0 && fcntl(fd, F_SETFD, FD_CLOEXEC) == 0 && getpeereid(fd, &uid, &gid) == 0 && uid == expected
        && setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled)) == 0;
}

int fan_listen(const char *path) {
    struct sockaddr_un addr = {0};
    int fd = local_socket(path, &addr);
    if (fd >= 0 && bind(fd, (struct sockaddr *)&addr, sizeof(addr)) == 0 && listen(fd, 1) == 0)
        return fd;
    if (fd >= 0) close(fd);
    return -1;
}

int fan_accept_root(int listener) {
    int fd = accept(listener, NULL, NULL);
    if (verify_peer(fd, 0)) return fd;
    if (fd >= 0) close(fd);
    return -1;
}

int fan_connect_owner(const char *path, uid_t owner) {
    struct sockaddr_un addr = {0};
    int fd = local_socket(path, &addr);
    if (fd >= 0 && connect(fd, (struct sockaddr *)&addr, sizeof(addr)) == 0 && verify_peer(fd, owner))
        return fd;
    if (fd >= 0) close(fd);
    return -1;
}

int fan_read_exact(int fd, void *data, size_t size, int timeout_ms) {
    uint8_t *buffer = data;
    uint64_t start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    while (size > 0) {
        uint64_t elapsed = (clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start) / 1000000;
        if (elapsed >= (uint64_t)timeout_ms) return 0;
        struct pollfd poller = {.fd = fd, .events = POLLIN};
        int ready = poll(&poller, 1, timeout_ms - (int)elapsed);
        if (ready < 0 && errno == EINTR) continue;
        if (ready <= 0) return 0;
        ssize_t bytes = read(fd, buffer, size);
        if (bytes < 0 && errno == EINTR) continue;
        if (bytes <= 0) return 0;
        buffer += bytes;
        size -= bytes;
    }
    return 1;
}

int fan_write_exact(int fd, const void *data, size_t size) {
    const uint8_t *buffer = data;
    while (size > 0) {
        ssize_t bytes = send(fd, buffer, size, MSG_DONTWAIT);
        if (bytes < 0 && errno == EINTR) continue;
        if (bytes <= 0) return 0;
        buffer += bytes;
        size -= bytes;
    }
    return 1;
}
