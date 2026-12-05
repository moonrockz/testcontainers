# Container requests and wait strategies

The package `moonrockz/testcontainers`. It is pure: it describes containers and does no I/O, so it builds on
wasm, wasm-gc, js and native. The package `moonrockz/testcontainers/runtime` starts containers from these
descriptions.

## Container requests

A `ContainerRequest` is an immutable description of a container. Each part is parsed when it enters the
request, so a request that exists is valid. Each `with_*` method gives a new request and leaves the earlier
one unchanged.

```mbt check
///|
test "describe a PostgreSQL container" {
  let request = @testcontainers.ContainerRequest::from_image(
      "postgres:18-alpine",
    )
    .with_exposed_port_text("5432")
    .with_env_text("POSTGRES_PASSWORD", "test")
    .with_wait(
      @testcontainers.WaitStrategy::listening_port(
        @testcontainers.ExposedPort::parse("5432"),
      ),
    )
  inspect(request.image(), content="postgres:18-alpine")
  inspect(request.exposed_ports()[0], content="5432/tcp")
}
```

A value that breaks a rule raises a typed error that names the input:

```mbt check
///|
test "rules are checked when a value enters" {
  let result : Result[_, @testcontainers.ImageReferenceError] = Ok(
    @testcontainers.ImageReference("Postgres:18"),
  ) catch {
    e => Err(e)
  }
  guard result is Err(UpperCaseRepository(text)) else {
    fail("expected an error")
  }
  inspect(text, content="Postgres:18")
}
```

| Type | Rule |
| --- | --- |
| `ImageReference` | `[registry/]repository[:tag][@digest]`, lower-case repository, tag `latest` by default |
| `ExposedPort` | 1 to 65535, with `tcp` (default), `udp` or `sctp` |
| `EnvName` | Not empty, no `=`, no NUL |
| `LabelKey` | Not empty, not under `org.testcontainers` (the library owns those labels) |
| `ContainerPath` | Absolute, no empty, `.` or `..` segment |
| `FileMode` | 0 to 0o7777 |
| `NetworkAlias` | A DNS label of 1 to 63 characters |
| `Duration` | Not negative, in milliseconds |

## Wait strategies

A wait strategy tells when a started container is ready. Each strategy has a startup timeout (60 seconds by
default) and a poll interval (100 milliseconds by default).

| Constructor | Ready when |
| --- | --- |
| `listening_port(port)` | A TCP connection to the mapped port succeeds |
| `log_message(text, times=1)` | The logs contain `text` at least `times` times |
| `http(path, port, accepted=success())` | A GET request gives a status in `accepted` |
| `health_check()` | The Docker health status is `healthy` |
| `command(command_line)` | The command in the container exits with code 0 |
| `all_of(strategies)` | Each strategy is ready, within the timeout of `all_of` |

When a request has no wait strategy, the runtime waits for its first exposed port. A request with no exposed
port is ready when its container runs.

```mbt check
///|
test "wait for a log line two times and a port" {
  let wait = @testcontainers.WaitStrategy::all_of(
    [
      @testcontainers.WaitStrategy::log_message(
        "database system is ready to accept connections",
        times=2,
      ),
      @testcontainers.WaitStrategy::listening_port(
        @testcontainers.ExposedPort::parse("5432"),
      ),
    ],
    timeout=@testcontainers.Duration::seconds(30),
  )
  inspect(wait.checks().length(), content="2")
  inspect(wait.timeout(), content="30000ms")
}
```
