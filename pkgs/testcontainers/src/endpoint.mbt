///|
/// A Docker Engine API endpoint that the library can connect to.
#derive(Eq, Debug)
pub enum Endpoint {
  /// A Unix socket at an absolute path.
  UnixSocket(String)
  /// A plain TCP connection.
  TcpHost(host~ : String, port~ : Int32)
}

///|
/// Raised when an endpoint value cannot be used.
#derive(Eq, Debug)
pub(all) suberror EndpointError {
  /// The text is not a valid `unix://<path>` or `tcp://<host>:<port>` endpoint.
  MalformedEndpoint(input~ : String, reason~ : String)
  /// The text has a form that the library does not support, such as `npipe://` or TLS.
  UnsupportedEndpoint(input~ : String, reason~ : String)
}

///|
/// Raised when the library cannot use a Docker Engine.
#derive(Eq, Debug)
pub(all) suberror DockerNotAvailable {
  /// No source gave an endpoint. `tried` lists each source in the order of the search.
  NoEndpointFound(tried~ : Array[String])
  /// The endpoint did not answer the Engine API ping.
  EngineDoesNotAnswer(endpoint~ : String, reason~ : String)
}

///|
/// Parses `unix://<absolute path>` or `tcp://<host>:<port>`.
pub fn Endpoint::parse(text : String) -> Endpoint raise EndpointError {
  if text.strip_prefix("unix://") is Some(rest) {
    let path = rest.to_owned()
    if !path.has_prefix("/") || path.length() < 2 {
      raise MalformedEndpoint(
        input=text,
        reason="the socket path is not an absolute path",
      )
    }
    return UnixSocket(path)
  }
  if text.strip_prefix("tcp://") is Some(rest) {
    let address = match rest.find("/") {
      Some(slash) => rest[:slash]
      None => rest
    }
    guard address.rev_find(":") is Some(colon) else {
      raise MalformedEndpoint(input=text, reason="the port is missing")
    }
    let host = address[:colon].to_owned()
    let port_text = address[colon + 1:].to_owned()
    if host.is_empty() {
      raise MalformedEndpoint(input=text, reason="the host is missing")
    }
    if port_text.is_empty() {
      raise MalformedEndpoint(input=text, reason="the port is missing")
    }
    let port = match parse_port_number(port_text) {
      Some(port) => port
      None =>
        raise MalformedEndpoint(
          input=text,
          reason="the port is not a number from 1 to 65535",
        )
    }
    let host = if host.has_prefix("[") && host.has_suffix("]") {
      host[1:host.length() - 1].to_owned()
    } else {
      host
    }
    return TcpHost(host~, port~)
  }
  let scheme = match text.find("://") {
    Some(at) => text[:at].to_owned()
    None => ""
  }
  if scheme.is_empty() {
    raise MalformedEndpoint(input=text, reason="the scheme is missing")
  }
  raise UnsupportedEndpoint(
    input=text,
    reason="the scheme \{scheme} is not supported; use unix:// or tcp://",
  )
}

///|
fn parse_port_number(text : String) -> Int32? {
  if text.length() > 5 {
    return None
  }
  let mut value = 0
  for c in text {
    if c < '0' || c > '9' {
      return None
    }
    value = value * 10 + (c.to_int() - '0'.to_int())
  }
  if value >= 1 && value <= 65535 {
    Some(value)
  } else {
    None
  }
}

///|
/// The endpoint in its text form.
pub fn Endpoint::to_string(self : Endpoint) -> String {
  match self {
    UnixSocket(path) => "unix://\{path}"
    TcpHost(host~, port~) =>
      if host.contains(":") {
        "tcp://[\{host}]:\{port}"
      } else {
        "tcp://\{host}:\{port}"
      }
  }
}

///|
pub impl Show for Endpoint with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// The source that gave the endpoint.
#derive(Eq, Debug)
pub(all) enum EndpointSource {
  DockerHostVariable
  PropertiesFile
  DefaultSocket
}

///|
/// The inputs of endpoint discovery, read once at the boundary.
pub(all) struct DiscoveryInput {
  /// Reads an environment variable.
  env : (String) -> String?
  /// The text of `~/.testcontainers.properties`, or `None` when the file does not exist.
  properties : String?
  /// Tells whether a socket path exists.
  exists : (String) -> Bool
}

///|
/// The endpoint that discovery found and its source.
#derive(Eq, Debug)
pub(all) struct Discovery {
  endpoint : Endpoint
  source : EndpointSource
}

///|
/// The value of `key` in Java properties text: `key=value` or `key: value` lines; `#` and `!` start
/// comments. The last line with the key wins.
pub fn property_value(text : String, key : String) -> String? {
  let mut found = None
  for raw in text.split("\n") {
    let line = raw.trim()
    if line.is_empty() || line.has_prefix("#") || line.has_prefix("!") {
      continue
    }
    let separator = match (line.find("="), line.find(":")) {
      (Some(a), Some(b)) => if a < b { a } else { b }
      (Some(a), None) => a
      (None, Some(b)) => b
      (None, None) => continue
    }
    if line[:separator].trim() == key {
      found = Some(line[separator + 1:].trim().to_owned())
    }
  }
  found
}

///|
/// The default Unix socket paths, in the order of the search.
pub fn default_socket_paths(home : String?) -> Array[String] {
  let paths = ["/var/run/docker.sock"]
  if home is Some(home) && !home.is_empty() {
    paths.push("\{home}/.docker/run/docker.sock")
    paths.push("\{home}/.docker/desktop/docker.sock")
  }
  paths
}

///|
fn check_tls(input : DiscoveryInput, text : String) -> Unit raise EndpointError {
  match (input.env)("DOCKER_TLS_VERIFY") {
    Some(value) if !value.is_empty() && value != "0" =>
      raise UnsupportedEndpoint(
        input=text,
        reason="TLS is not supported (DOCKER_TLS_VERIFY is set)",
      )
    _ => ()
  }
}

///|
/// Finds the endpoint: `DOCKER_HOST`, then `docker.host` in the properties text, then the first default
/// socket that exists. It does no I/O; the runtime gives the inputs.
pub fn discover_endpoint(input : DiscoveryInput) -> Discovery raise {
  match (input.env)("DOCKER_HOST") {
    Some(text) if !text.is_empty() => {
      let endpoint = Endpoint::parse(text)
      check_tls(input, text)
      return { endpoint, source: DockerHostVariable, }
    }
    _ => ()
  }
  if input.properties is Some(properties) &&
    property_value(properties, "docker.host") is Some(text) &&
    !text.is_empty() {
    let endpoint = Endpoint::parse(text)
    check_tls(input, text)
    return { endpoint, source: PropertiesFile, }
  }
  let paths = default_socket_paths((input.env)("HOME"))
  for path in paths {
    if (input.exists)(path) {
      return { endpoint: UnixSocket(path), source: DefaultSocket, }
    }
  }
  let tried = ["DOCKER_HOST", "~/.testcontainers.properties (docker.host)"]
  tried.push_iter(paths.iter())
  raise NoEndpointFound(tried~)
}

///|
/// The host where the mapped ports of containers are: `TESTCONTAINERS_HOST_OVERRIDE`, else the host of a
/// TCP endpoint, else `localhost`.
pub fn container_host(endpoint : Endpoint, env : (String) -> String?) -> String {
  match env("TESTCONTAINERS_HOST_OVERRIDE") {
    Some(host) if !host.is_empty() => host
    _ =>
      match endpoint {
        TcpHost(host~, ..) => host
        UnixSocket(_) => "localhost"
      }
  }
}
