// Makes a Unix socket file that refuses connections, for the "Engine does not answer" scenario.
#include <errno.h>
#include <string.h>
#include <moonbit.h>
#ifndef _WIN32
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#endif

#ifdef _WIN32
MOONBIT_FFI_EXPORT int32_t tc_test_stale_socket(moonbit_bytes_t path) {
  (void)path;
  return -ENOSYS;
}
#else
// Binds the path and closes the socket without listen, so a connect to the path is refused.
MOONBIT_FFI_EXPORT int32_t tc_test_stale_socket(moonbit_bytes_t path) {
  int32_t len = Moonbit_array_length(path);
  struct sockaddr_un addr;
  memset(&addr, 0, sizeof(addr));
  addr.sun_family = AF_UNIX;
  if (len <= 0 || (size_t)len >= sizeof(addr.sun_path)) {
    return -ENAMETOOLONG;
  }
  memcpy(addr.sun_path, path, (size_t)len);
  unlink(addr.sun_path);
  int fd = socket(AF_UNIX, SOCK_STREAM, 0);
  if (fd < 0) {
    return -errno;
  }
  if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
    int err = errno;
    close(fd);
    return -err;
  }
  close(fd);
  return 0;
}
#endif
