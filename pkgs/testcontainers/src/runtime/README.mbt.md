# Run containers

The package `moonrockz/testcontainers/runtime`. It starts the containers that the package
`moonrockz/testcontainers` describes. It runs on native only, because it uses sockets.

## Sessions

A session finds the Docker Engine, makes a session identifier and labels each container with it. When the
session ends, it removes each container that it started and that still exists.

The Docker Engine is the first of:

1. `DOCKER_HOST` (`unix://<path>` or `tcp://<host>:<port>`; TLS is not supported).
2. `docker.host` in `~/.testcontainers.properties`.
3. `/var/run/docker.sock`, `$HOME/.docker/run/docker.sock`, `$HOME/.docker/desktop/docker.sock`.

The mapped ports are on `TESTCONTAINERS_HOST_OVERRIDE` when it is set, else on the host of a TCP endpoint,
else on `localhost`.

## Container lifecycle

```text
request --pull? --> create --> copy files --> start --> wait --> after_start --> running container
scope ends (success, error or cancellation) --> remove
```

`with_container` starts a container, gives it to the body and removes it when the body ends:

```mbt check
///|
async fn read_greeting(session : @runtime.Session) -> String {
  let request = @tc.ContainerRequest::from_image("alpine:3.22")
    .with_command(@tc.CommandLine(["sleep", "60"]))
    .with_file(
      @tc.ContainerFile(@tc.ContainerPath("/opt/greeting.txt"), b"hello"),
    )
  @runtime.with_container(session, request, container => {
    container.exec(@tc.CommandLine(["cat", "/opt/greeting.txt"])).stdout
  })
}

///|
async fn greeting_example() -> Unit {
  let greeting = @runtime.with_session(read_greeting)
  println(greeting)
}

///|
test "the example compiles; it needs a Docker Engine to run" {
  let _ = greeting_example
}
```

A running `Container` gives:

| Operation | Result |
| --- | --- |
| `host()` | The host of the mapped ports |
| `mapped_port(port)` | The published host port, or `PortNotExposed` |
| `exec(command)` | `ExecResult` with the exit code, the standard output and the standard error |
| `logs()` | The standard output and the standard error, as separate values |
| `copy_file(file)` | Writes a file into the container with its mode |
| `stop()` | Removes the container and its anonymous volumes; after it, each operation raises `ContainerRemoved` |

The Docker Engine kills the container at `stop`, because a test container holds no data to keep.
`Container::start` and `stop` exist for a container that lives longer than one scope; the session removes
it when the session ends.

## Start failures

When a step fails, the runtime removes the container, if it was created, and raises one of:

| Error | When |
| --- | --- |
| `StartFailed(image, step, message, logs)` | A pull, create, copy or start failed. `message` is the message of the Docker Engine. |
| `NotReady(image, strategy, elapsed_ms, exit_code, reason, logs)` | The wait strategy did not succeed before its timeout, or the container exited |
| `NoHealthCheck(image)` | The wait strategy needs a health check, and the container has none |

`logs` holds the last 50 log lines of the container.

```mbt check
///|
async fn start_or_report(session : @runtime.Session) -> Unit {
  let request = @tc.ContainerRequest::from_image("acme/does-not-exist:1")
  @runtime.with_container(session, request, _ => ()) catch {
    @runtime.StartFailed(step~, message~, ..) =>
      println("start failed at \{step.to_string()}: \{message}")
    error => raise error
  }
}

///|
test "the failure example compiles" {
  let _ = start_or_report
}
```
