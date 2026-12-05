///|
#borrow(path)
extern "C" fn unix_connect(path : Bytes) -> Int32 = "tc_test_unix_connect"

///|
extern "C" fn as_fd(fd : Int32) -> @types.Fd = "tc_test_fd_identity"

///|
async test "ping through a Unix socket" {
  @docker.with_docker("ping through a Unix socket", client => {
    guard client.endpoint() is UnixSocket(_) else {
      println("skipped: the endpoint is not a Unix socket")
      return
    }
    client.ping()
  })
}

///|
/// Forwards one HTTP exchange from a TCP connection to the Unix socket of the Docker Engine. The request
/// asks to close the connection, so the answer ends when the Docker Engine closes its side.
async fn forward(tcp : @socket.Tcp, socket_path : String) -> Unit {
  guard tcp.read_until(b"\r\n\r\n", include_delimiter=true) is Some(head) else {
    return
  }
  let fd = unix_connect(@utf8.encode(socket_path))
  guard fd >= 0 else { fail("cannot connect to \{socket_path}") }
  let upstream = @raw_fd.RawFdStream(as_fd(fd))
  defer upstream.close()
  upstream.write(head)
  tcp.write(upstream.read_all())
}

///|
async test "ping through a TCP endpoint" {
  @docker.with_docker("ping through a TCP endpoint", client => {
    guard client.endpoint() is UnixSocket(socket_path) else {
      println("skipped: the endpoint is not a Unix socket")
      return
    }
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    defer server.close()
    let port = server
      .local_addr()
      .to_string()
      .split(":")
      .last()
      .unwrap()
      .to_owned()
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        let tcp = server.accept()
        defer tcp.close()
        forward(tcp, socket_path)
      })
      let tcp_client = @runtime.DockerClient::for_endpoint(
        @tc.Endpoint::parse("tcp://127.0.0.1:\{port}"),
      )
      tcp_client.ping()
    })
  })
}
