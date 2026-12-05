///|
fn base() -> @testcontainers.ContainerRequest raise {
  @testcontainers.ContainerRequest::from_image("alpine:3.22")
}

///|
test "immutable requests: two requests from one base" {
  let request = base()
  let first = request.with_env_text("A", "1")
  let second = request.with_env_text("A", "2")
  let a = @testcontainers.EnvName("A")
  assert_eq(first.env_value(a), Some("1"))
  assert_eq(second.env_value(a), Some("2"))
  assert_eq(request.env_value(a), None)
}

///|
test "a later environment value replaces an earlier one" {
  let request = base().with_env_text("A", "1").with_env_text("A", "2")
  assert_eq(request.env().length(), 1)
  assert_eq(request.env_value(@testcontainers.EnvName("A")), Some("2"))
}

///|
test "environment name with an equals sign leaves the request unchanged" {
  let request = base()
  let result = Ok(request.with_env_text("A=B", "x")) catch { e => Err(e) }
  assert_true(result is Err(InvalidEnvName("A=B")))
  assert_eq(request.env().length(), 0)
}

///|
test "reserved label" {
  let request = base()
  let result = Ok(request.with_label_text("org.testcontainers.session-id", "x")) catch {
    e => Err(e)
  }
  assert_true(result is Err(ReservedLabelKey(_)))
  let labelled = base().with_label_text("com.acme.team", "core")
  assert_eq(labelled.labels().length(), 1)
}

///|
test "exposing a port two times has no effect" {
  let request = base()
    .with_exposed_port_text("80")
    .with_exposed_port_text("80/tcp")
    .with_exposed_port_text("53/udp")
  assert_eq(request.exposed_ports().length(), 2)
}

///|
test "files to copy keep path, mode and content" {
  let path = @testcontainers.ContainerPath(
    "/docker-entrypoint-initdb.d/init.sql",
  )
  let content = b"CREATE TABLE items (id int);"
  let request = base().with_file(
    @testcontainers.ContainerFile(
      path,
      content,
      mode=@testcontainers.FileMode(0o644),
    ),
  )
  let file = request.files()[0]
  assert_eq(file.path().to_string(), "/docker-entrypoint-initdb.d/init.sql")
  assert_eq(file.mode().bits(), 0o644)
  assert_eq(file.content(), content)
}

///|
test "default pull policy is if-missing" {
  assert_eq(base().pull_policy(), IfMissing)
  assert_eq(base().with_pull_policy(Always).pull_policy(), Always)
}

///|
test "networks with aliases" {
  let network = @testcontainers.NetworkName("tc-net")
  let db_alias = @testcontainers.NetworkAlias("db")
  let request = base().with_network(network, aliases=[db_alias])
  assert_eq(request.networks().length(), 1)
  assert_eq(request.networks()[0].network().to_string(), "tc-net")
  assert_eq(request.networks()[0].aliases()[0].to_string(), "db")
}

///|
test "default wait is the first exposed port, else none" {
  assert_true(base().effective_wait() is None)
  let request = base().with_exposed_port_text("80")
  guard request.effective_wait() is Some(wait) else {
    fail("expected a wait strategy")
  }
  guard wait.checks() is [ListeningPort(port)] else {
    fail("expected one listening-port check")
  }
  assert_eq(port.to_string(), "80/tcp")
}
