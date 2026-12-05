///|
#borrow(path)
extern "C" fn unix_connect(path : Bytes) -> Int32 = "tc_unix_connect"

///|
extern "C" fn unix_supported() -> Int32 = "tc_unix_supported"

///|
/// Whether the runtime can connect to a Unix socket endpoint on this platform. It cannot on Windows, where a
/// Docker Engine must be reached through `DOCKER_HOST=tcp://<host>:<port>`.
pub fn unix_sockets_supported() -> Bool {
  unix_supported() != 0
}

///|
extern "C" fn as_fd(fd : Int32) -> @types.Fd = "tc_fd_identity"

///|
#borrow(buf)
extern "C" fn strerror_into(err : Int32, buf : Bytes) -> Int32 = "tc_strerror"

///|
fn os_message(err : Int32) -> String {
  let buf = Bytes::make(256, b'\x00')
  let length = strerror_into(err, buf)
  @utf8.decode_lossy(buf[:length])
}

///|
/// An open connection to the Docker Engine. Both kinds give the same reads and writes, so the rest of the
/// runtime does not know the endpoint kind.
priv enum Connection {
  Unix(@raw_fd.RawFdStream)
  Tcp(@socket.Tcp)
}

///|
async fn Connection::open(endpoint : @tc.Endpoint) -> Connection {
  match endpoint {
    UnixSocket(path) => {
      if !unix_sockets_supported() {
        raise @tc.EngineDoesNotAnswer(
          endpoint=endpoint.to_string(),
          reason="Unix socket endpoints are not supported on this platform; set DOCKER_HOST to tcp://<host>:<port>",
        )
      }
      let fd = unix_connect(@utf8.encode(path))
      if fd < 0 {
        raise @tc.EngineDoesNotAnswer(
          endpoint=endpoint.to_string(),
          reason=os_message(-fd),
        )
      }
      Unix(@raw_fd.RawFdStream(as_fd(fd)))
    }
    TcpHost(host~, port~) => {
      let tcp = @socket.Tcp::connect_to_host(host, port=port.to_uint16()) catch {
        error =>
          raise @tc.EngineDoesNotAnswer(
            endpoint=endpoint.to_string(),
            reason=error.to_string(),
          )
      }
      Tcp(tcp)
    }
  }
}

///|
async fn Connection::write(self : Connection, data : BytesView) -> Unit {
  match self {
    Unix(stream) => stream.write(data)
    Tcp(tcp) => tcp.write(data)
  }
}

///|
async fn Connection::read(self : Connection) -> Bytes? {
  match self {
    Unix(stream) => stream.read()
    Tcp(tcp) => tcp.read()
  }
}

///|
fn Connection::close(self : Connection) -> Unit {
  match self {
    Unix(stream) => stream.close()
    Tcp(tcp) => tcp.close()
  }
}

///|
/// Sends one request on a new connection and reads the response. The request asks the Docker Engine to
/// close the connection, so a response without a length ends when the connection closes.
async fn exchange(
  endpoint : @tc.Endpoint,
  request : @engine.EngineRequest,
  host_header~ : String = "docker",
  extra_headers~ : ArrayView[(String, String)] = [],
) -> @engine.HttpResponse {
  let connection = Connection::open(endpoint)
  defer connection.close()
  let headers = match request.content_type {
    Some(content_type) => [("Content-Type", content_type)]
    None => []
  }
  headers.append(extra_headers.to_owned())
  connection.write(
    @engine.encode_request(
      request.verb,
      request.target,
      host=host_header,
      headers~,
      body?=request.body,
    ),
  )
  // The response to a HEAD request has no body, even with a `Content-Length` header.
  let head_request = request.verb is Head
  let received = @buffer.Buffer()
  while true {
    match connection.read() {
      Some(chunk) => {
        received.write_bytesview(chunk)
        if @engine.decode_response(received.to_bytes(), head_request~)
          is Complete(response, ..) {
          return response
        }
      }
      None =>
        match
          @engine.decode_response(
            received.to_bytes(),
            at_eof=true,
            head_request~,
          ) {
          Complete(response, ..) => return response
          NeedMore => raise @engine.TruncatedResponse
        }
    }
  }
  raise @engine.TruncatedResponse
}

///|
/// A connection target for the Docker Engine API: the endpoint and the host where mapped ports are.
pub struct DockerClient {
  endpoint : @tc.Endpoint
  host : String
}

///|
/// The endpoint that the client uses.
pub fn DockerClient::endpoint(self : DockerClient) -> @tc.Endpoint {
  self.endpoint
}

///|
/// The host where the mapped ports of containers are.
pub fn DockerClient::host(self : DockerClient) -> String {
  self.host
}

///|
/// Sends one Engine API request and gives the response, whatever its status.
pub async fn DockerClient::send(
  self : DockerClient,
  request : @engine.EngineRequest,
) -> @engine.HttpResponse {
  exchange(self.endpoint, request)
}

///|
/// Sends a ping and raises `EngineDoesNotAnswer` when the answer is not `OK`.
pub async fn DockerClient::ping(self : DockerClient) -> Unit {
  let response = @async.with_timeout(
    10000,
    () => self.send(@engine.ping()),
    error=@tc.EngineDoesNotAnswer(
      endpoint=self.endpoint.to_string(),
      reason="no answer to the ping in 10 seconds",
    ),
  )
  if response.status() != 200 || response.text().trim() != "OK" {
    raise @tc.EngineDoesNotAnswer(
      endpoint=self.endpoint.to_string(),
      reason="the ping answer is \{response.status()} \{response.text().trim()}",
    )
  }
}

///|
/// Makes a client for an endpoint, with the container host from the environment. It does not connect.
pub fn DockerClient::for_endpoint(endpoint : @tc.Endpoint) -> DockerClient {
  { endpoint, host: @tc.container_host(endpoint, @env.get_env_var), }
}

///|
/// Reads the environment, `~/.testcontainers.properties` and the default socket paths once, and finds the
/// endpoint.
pub async fn discover() -> @tc.Discovery {
  let home = @env.get_env_var("HOME")
  let properties = match home {
    Some(home) => read_text_file("\{home}/.testcontainers.properties")
    None => None
  }
  let existing = []
  for path in @tc.default_socket_paths(home) {
    if @fs.exists(path) {
      existing.push(path)
    }
  }
  @tc.discover_endpoint({
    env: @env.get_env_var,
    properties,
    exists: path => existing.contains(path),
  })
}

///|
async fn read_text_file(path : String) -> String? {
  try {
    if !@fs.exists(path) {
      return None
    }
    let file = @fs.open(path, mode=ReadOnly)
    defer file.close()
    Some(@utf8.decode_lossy(file.read_all()))
  } catch {
    _ => None
  }
}

///|
/// Finds the endpoint and checks that the Docker Engine answers a ping.
pub async fn connect() -> DockerClient {
  let client = DockerClient::for_endpoint(discover().endpoint)
  client.ping()
  client
}
