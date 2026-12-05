// Unix-socket client for the TCP forwarding test.
#include <errno.h>
#include <stdint.h>
#include <string.h>
#include <moonbit.h>
#ifdef _WIN32
// The tests that use these helpers run only on a Unix socket endpoint, which Windows does not have.
MOONBIT_FFI_EXPORT int32_t tc_test_unix_connect(moonbit_bytes_t path) {
  (void)path;
  return -ENOSYS;
}

MOONBIT_FFI_EXPORT void *tc_test_fd_identity(int32_t fd) {
  return (void *)(intptr_t)fd;
}
#else
#include <fcntl.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

static int fill_address(struct sockaddr_un *addr, moonbit_bytes_t path) {
  int32_t len = Moonbit_array_length(path);
  memset(addr, 0, sizeof(*addr));
  addr->sun_family = AF_UNIX;
  if (len <= 0 || (size_t)len >= sizeof(addr->sun_path)) {
    return -ENAMETOOLONG;
  }
  memcpy(addr->sun_path, path, (size_t)len);
  return 0;
}

// Connects to a Unix socket and gives a non-blocking descriptor, or the negative errno.
MOONBIT_FFI_EXPORT int32_t tc_test_unix_connect(moonbit_bytes_t path) {
  struct sockaddr_un addr;
  int rc = fill_address(&addr, path);
  if (rc != 0) {
    return rc;
  }
  int fd = socket(AF_UNIX, SOCK_STREAM, 0);
  if (fd < 0) {
    return -errno;
  }
  if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
    int err = errno;
    close(fd);
    return -err;
  }
  fcntl(fd, F_SETFL, fcntl(fd, F_GETFL, 0) | O_NONBLOCK);
  return fd;
}

MOONBIT_FFI_EXPORT int32_t tc_test_fd_identity(int32_t fd) {
  return fd;
}
#endif
