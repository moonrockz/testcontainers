///|
fn env_of(pairs : Array[(String, String)]) -> (String) -> String? {
  let map = Map::from_array(pairs)
  name => map.get(name)
}

///|
fn input(
  env~ : Array[(String, String)] = [],
  properties? : String,
  sockets~ : Array[String] = [],
) -> @testcontainers.DiscoveryInput {
  let env = env_of(env)
  { env, properties, exists: path => sockets.contains(path), }
}

///|
/// The outcome of discovery as data, so that a test can match it.
priv enum Outcome {
  Found(@testcontainers.Discovery)
  Failed(Error)
}

///|
fn discover(input : @testcontainers.DiscoveryInput) -> Outcome {
  Found(@testcontainers.discover_endpoint(input)) catch {
    e => Failed(e)
  }
}

///|
test "DOCKER_HOST wins" {
  let result = discover(
    input(
      env=[("DOCKER_HOST", "unix:///tmp/docker.sock")],
      properties="docker.host=tcp://10.0.0.5:2375\n",
      sockets=["/var/run/docker.sock"],
    ),
  )
  guard result is Found(found) else { fail("expected an endpoint") }
  assert_eq(found.endpoint.to_string(), "unix:///tmp/docker.sock")
  assert_eq(found.source, DockerHostVariable)
}

///|
test "properties file before default sockets" {
  guard discover(
      input(properties="# settings\ndocker.host = tcp://10.0.0.5:2375\n", sockets=[
        "/var/run/docker.sock",
      ]),
    )
    is Found(found) else {
    fail("expected an endpoint")
  }
  guard found.endpoint is TcpHost(host~, port~) else { fail("expected TCP") }
  assert_eq(host, "10.0.0.5")
  assert_eq(port, 2375)
  assert_eq(found.source, PropertiesFile)
}

///|
test "default socket" {
  let home = "/Users/tester"
  guard discover(
      input(env=[("HOME", home)], sockets=[
        "/Users/tester/.docker/run/docker.sock",
      ]),
    )
    is Found(found) else {
    fail("expected an endpoint")
  }
  assert_eq(
    found.endpoint,
    @testcontainers.Endpoint::parse(
      "unix:///Users/tester/.docker/run/docker.sock",
    ),
  )
  assert_eq(found.source, DefaultSocket)
}

///|
test "default socket order" {
  guard discover(
      input(env=[("HOME", "/h")], sockets=[
        "/h/.docker/desktop/docker.sock", "/var/run/docker.sock",
      ]),
    )
    is Found(found) else {
    fail("expected an endpoint")
  }
  assert_eq(found.endpoint.to_string(), "unix:///var/run/docker.sock")
}

///|
test "nothing found lists each source" {
  let result = discover(input(env=[("HOME", "/h")], properties="other=1"))
  guard result is Failed(error) else { fail("expected an error") }
  guard error is @testcontainers.DockerNotAvailable::NoEndpointFound(tried~) else {
    fail("unexpected error \{error}")
  }
  assert_eq(tried, [
    "DOCKER_HOST", "~/.testcontainers.properties (docker.host)", "/var/run/docker.sock",
    "/h/.docker/run/docker.sock", "/h/.docker/desktop/docker.sock",
  ])
}

///|
fn parse_error(text : String) -> @testcontainers.EndpointError? {
  try {
    let _ = @testcontainers.Endpoint::parse(text)
    None
  } catch {
    e => Some(e)
  }
}

///|
test "unsupported scheme" {
  guard parse_error("npipe:////./pipe/docker_engine")
    is Some(UnsupportedEndpoint(input~, ..)) else {
    fail("expected an unsupported-endpoint error")
  }
  assert_eq(input, "npipe:////./pipe/docker_engine")
}

///|
test "TLS requested" {
  let result = discover(
    input(env=[
      ("DOCKER_HOST", "tcp://10.0.0.5:2376"),
      ("DOCKER_TLS_VERIFY", "1"),
    ]),
  )
  guard result is Failed(error) else { fail("expected an error") }
  guard error is @testcontainers.EndpointError::UnsupportedEndpoint(reason~, ..) else {
    fail("unexpected error \{error}")
  }
  assert_true(reason.contains("TLS"))
  // DOCKER_TLS_VERIFY=0 means no TLS.
  assert_true(
    discover(
      input(env=[
        ("DOCKER_HOST", "tcp://10.0.0.5:2375"),
        ("DOCKER_TLS_VERIFY", "0"),
      ]),
    )
    is Found(_),
  )
}

///|
test "malformed endpoints" {
  guard parse_error("tcp://10.0.0.5")
    is Some(MalformedEndpoint(input~, reason~)) else {
    fail("expected a parse error")
  }
  assert_eq(input, "tcp://10.0.0.5")
  assert_true(reason.contains("port is missing"))
  assert_true(parse_error("tcp://10.0.0.5:") is Some(MalformedEndpoint(..)))
  assert_true(parse_error("tcp://:2375") is Some(MalformedEndpoint(..)))
  assert_true(parse_error("tcp://h:0") is Some(MalformedEndpoint(..)))
  assert_true(parse_error("tcp://h:65536") is Some(MalformedEndpoint(..)))
  assert_true(
    parse_error("unix://relative.sock") is Some(MalformedEndpoint(..)),
  )
  assert_true(
    parse_error("/var/run/docker.sock") is Some(MalformedEndpoint(..)),
  )
  assert_true(parse_error("tcp://h:65535") is None)
  assert_eq(
    @testcontainers.Endpoint::parse("tcp://[::1]:2375").to_string(),
    "tcp://[::1]:2375",
  )
}

///|
test "container host" {
  let tcp = @testcontainers.Endpoint::parse("tcp://10.0.0.5:2375")
  let unix = @testcontainers.Endpoint::parse("unix:///var/run/docker.sock")
  let override_env = env_of([("TESTCONTAINERS_HOST_OVERRIDE", "192.168.1.20")])
  assert_eq(@testcontainers.container_host(tcp, override_env), "192.168.1.20")
  assert_eq(@testcontainers.container_host(tcp, env_of([])), "10.0.0.5")
  assert_eq(@testcontainers.container_host(unix, env_of([])), "localhost")
}

///|
test "property values" {
  let text = "! comment\n#docker.host=x\ndocker.host: tcp://a:1\nryuk.disabled=true\ndocker.host=tcp://b:2\n"
  assert_eq(
    @testcontainers.property_value(text, "docker.host"),
    Some("tcp://b:2"),
  )
  assert_eq(@testcontainers.property_value(text, "ryuk.disabled"), Some("true"))
  assert_eq(@testcontainers.property_value(text, "missing"), None)
}
