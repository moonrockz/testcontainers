// Connects to a Unix socket. moonbitlang/core/async has no Unix-socket client yet, so this stub opens the
// socket and gives the file descriptor to RawFdStream, which does the asynchronous reads and writes.
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <moonbit.h>

// Gives a non-blocking descriptor, or the negative errno when the connect fails.
MOONBIT_FFI_EXPORT int32_t tc_unix_connect(moonbit_bytes_t path) {
  int32_t len = Moonbit_array_length(path);
  struct sockaddr_un addr;
  memset(&addr, 0, sizeof(addr));
  addr.sun_family = AF_UNIX;
  if (len <= 0 || (size_t)len >= sizeof(addr.sun_path)) {
    return -ENAMETOOLONG;
  }
  memcpy(addr.sun_path, path, (size_t)len);
  int fd = socket(AF_UNIX, SOCK_STREAM, 0);
  if (fd < 0) {
    return -errno;
  }
  if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
    int err = errno;
    close(fd);
    return -err;
  }
  int flags = fcntl(fd, F_GETFL, 0);
  fcntl(fd, F_SETFL, flags | O_NONBLOCK);
  fcntl(fd, F_SETFD, FD_CLOEXEC);
  return fd;
}

// The descriptor type of moonbitlang/core/async is the OS descriptor, so the conversion is the identity.
MOONBIT_FFI_EXPORT int32_t tc_fd_identity(int32_t fd) {
  return fd;
}

// Writes the message of an errno value into buf and gives its length.
MOONBIT_FFI_EXPORT int32_t tc_strerror(int32_t err, moonbit_bytes_t buf) {
  const char *message = strerror(err);
  int32_t cap = Moonbit_array_length(buf);
  int32_t len = (int32_t)strlen(message);
  if (len > cap) {
    len = cap;
  }
  memcpy(buf, message, (size_t)len);
  return len;
}
