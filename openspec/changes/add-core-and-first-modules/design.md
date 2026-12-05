# Design

## Context

See [proposal.md](proposal.md) for the motivation. The repository is a scaffold: seven modules with
only a `version()` function. The specs of this change are under [specs/](specs/).

Constraints that shape the design:

- MoonBit has no Docker client. The Engine API is HTTP/1.1 with JSON over a Unix socket or TCP.
- `moonbitlang/core/async`, which ships with the MoonBit core library (the runtime that moonspec 0.13.0
  also uses), has TCP sockets, timers, task groups, processes and `raw_fd.RawFdStream`, which gives
  async reads and writes on any file descriptor. It has no Unix-socket client, and its HTTP client
  only opens TCP or TLS connections from a URL. The separate `moonbitlang/async` module is not used,
  because two async runtimes cannot share one event loop.
- The repository rules require pure library code on wasm, wasm-gc, js and native, with I/O in
  boundary packages only (AGENTS.md, Development style).
- The behavior must match what users of the other Testcontainers languages expect: labels, Ryuk,
  environment variables and wait strategies.

## Goals / Non-Goals

**Goals:**

- A test on native starts any of the six containers with one call and gets typed connection details.
- No leaked containers, also after a crash or a cancelled test.
- All rules that do not need Docker (parsing, Engine API messages, the HTTP codec, wait decisions,
  connection URLs) are pure and tested on four targets.

**Non-Goals:**

- A complete Docker SDK. The engine package covers only the endpoints that Testcontainers needs.
- Product clients. The acceptance tests check products with commands inside the container or with
  plain HTTP.

## Decisions

The decisions follow one test from start to end:

```moonbit
async test "items repository" {
  @testcontainers.with_session(async fn(session) {
    @postgres.with_postgres(session, @postgres.PostgresRequest(), async fn(pg) {
      let url = pg.connection_url() // postgres://test:test@localhost:55021/test
      ...
    })
  })
}
```

```mermaid
sequenceDiagram
  participant T as Test
  participant S as Session (runtime)
  participant D as Docker Engine
  participant R as Ryuk
  T->>S: with_session
  S->>D: GET /_ping (endpoint found)
  S->>D: create + start testcontainers/ryuk
  S->>R: label=org.testcontainers.session-id=<id>
  R-->>S: ACK
  T->>S: with_postgres(request)
  S->>D: POST /images/create (if missing)
  S->>D: POST /containers/create (labels, ports, env)
  S->>D: PUT /containers/{id}/archive (init scripts)
  S->>D: POST /containers/{id}/start
  S->>D: GET /containers/{id}/json (mapped ports)
  loop until ready or timeout
    S->>D: exec pg_isready -h 127.0.0.1
  end
  S-->>T: PostgresContainer
  T->>S: scope ends
  S->>D: stop + DELETE /containers/{id}?v=true
  S->>R: close connection
```

### PKG-1. Packages and modules

The core module `moonrockz/testcontainers` has three packages:

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers` | Domain types, `ContainerRequest`, `WaitStrategy`, `Endpoint` parsing, labels, wait decisions | all four |
| `moonrockz/testcontainers/engine` | Engine API request and response values, JSON codecs, HTTP/1.1 codec, Docker stream framing, tar writer | all four |
| `moonrockz/testcontainers/runtime` | Transport, endpoint discovery, `Session`, `Container`, `Network`, the wait loop, Ryuk | native |

Each container module has the same split: the root package holds its request, its settings types and
its connection details (pure), and a `runtime` package holds `run` and `with_<name>` (native).

A container module imports the core and no other container module. Testcontainers for Java and Go
also ship one artifact for each module. Alternative: one module with subpackages. It is simpler to
release, but every user gets every module and its tests.

### ENG-1. Transport: Unix socket through a file descriptor

At the "endpoint found" step, the runtime opens a connection for each Engine API request:

- `unix://<path>`: a C stub in the runtime package calls `socket(AF_UNIX, SOCK_STREAM)` and
  `connect`, and gives the file descriptor. `RawFdStream` then does the async reads and writes. The
  stub is about 30 lines and has a native-only `moon.pkg` entry with a comment that gives the reason.
- `tcp://<host>:<port>`: `@socket.Tcp::connect_to_host`.

Both give the same reader and writer, so the rest of the runtime does not know the endpoint kind.
Alternative: wait for Unix-socket support in `moonbitlang/core/async`. That blocks the change on another
team. When it arrives, only the stub goes away.

A failed connect becomes `DockerNotAvailable` with the endpoint and the OS error (core/docker-endpoint).

### ENG-2. Our own HTTP/1.1 codec, pure

The `moonrockz/testcontainers/engine` package encodes requests and decodes responses as byte values:
status line, headers, `Content-Length` bodies and chunked bodies. It also decodes the Docker stream
framing of logs and exec output (an 8-byte header with the stream id and length) and writes tar
archives for `PUT /archive`. Each decoder is incremental: it takes bytes and gives either a value or
"need more bytes", so the runtime drives it from the socket and the tests drive it from fixtures on
four targets.

The async HTTP client cannot use a socket that we open. A pure codec is also testable without Docker.
The engine uses Engine API version `v1.44` in each path, which Docker Engine 25 and later accept.

### REQ-1. Requests are values built from parsed parts

`ContainerRequest(image)` takes an `ImageReference`. The builder methods take parsed types
(`ExposedPort`, `EnvName`, `LabelKey`, `ContainerPath`, `FileMode`, `Duration`) and give a new
request (core/container-requests). Text overloads such as `with_exposed_port_text("5432")` parse and
raise a typed error, so a test can stay short. Reserved `org.testcontainers*` labels are rejected
when a caller adds them, and the runtime adds them at create time.

The request is a struct with private fields over immutable collections (`@immut/sorted_map`,
`@immut/array`), so two builders from one base cannot affect each other.

### LIFE-1. Scoped use as the main API

`with_session` and `with_container` (and each module's `with_<name>`) take an async body. They use a
`moonbitlang/core/async` task group with a `defer` that stops and removes the resource, so cleanup runs on
success, on error and on cancellation. `Session::start` and `Container::stop` also exist for callers
that need a longer life, and Ryuk covers the case where they forget.

`Container` is the running state; there is no "created" container value in the public API, so a
caller cannot ask for the mapped port of a container that has not started. After `stop`, the handle
holds a removed state and each operation raises `ContainerRemoved`.

Comparison: testcontainers-java uses `try-with-resources` and JUnit rules, and testcontainers-go uses
`t.Cleanup`. MoonBit has neither, and the scope function gives the same guarantee.

At the start, a failure after create removes the container before the error goes to the caller, and
the error carries the step (`Pull`, `Create`, `Copy`, `Start`, `Wait`) and the last 50 log lines.

### WAIT-1. Wait strategies: pure decisions, impure probes

`WaitStrategy` is an enum: `ListeningPort(ExposedPort)`, `LogMessage(text, times)`,
`Http(path, port, accepted)`, `HealthCheck`, `Command(argv)` and `AllOf(Array[WaitStrategy])`, each
with a timeout and a poll interval (default 60 seconds and 100 milliseconds).

The runtime runs one probe for each strategy and gives an observation (port open, log text, status
code, health status, exit code, container exited). A pure function takes the strategy and the
observations so far and gives `Ready`, `NotYet` or `Failed(reason)`. The decision rules are tested on
four targets without Docker; only the probes need native.

The listening-port probe connects from the test host to the mapped port. testcontainers-java also
checks inside the container with `/proc/net/tcp`. We do not, because some images have no shell, and
a host connection proves what the test needs. Docker Desktop accepts a connection on a mapped port
before the process listens, so each module adds a product-level strategy (MODS-1).

### REAP-1. Ryuk and session labels

The session start reads the environment and the properties file once (at the boundary), then:

1. Makes the session identifier from 16 random bytes, as 32 hexadecimal characters.
2. Starts `testcontainers/ryuk` with a pinned tag, the socket mounted at `/var/run/docker.sock`, and
   port `8080/tcp` exposed.
3. Connects to the mapped port, sends `label=org.testcontainers.session-id=<id>\n` and waits up to
   10 seconds for `ACK\n`.
4. Keeps the connection open in a task of the session group. When the connection closes, Ryuk
   removes the labelled resources after its delay.

The labels and environment variables are those of the other languages, so `docker ps --filter
label=org.testcontainers` and existing Ryuk settings work. `org.testcontainers.lang` is `moonbit`.

### NET-1. Networks

`Network` is a session resource with a unique name `tc-<session id>-<n>`. A request attaches with
`with_network(network, aliases)`. The runtime passes the first network in `NetworkingConfig` at
create and connects the others before start, because the create call accepts one network only.

### MODS-1. Readiness of each container module

| Module | Default image (pinned at implementation) | Readiness |
| --- | --- | --- |
| postgres | `postgres:18-alpine` | `Command(pg_isready -h 127.0.0.1 -U <user> -d <db>)` and `ListeningPort(5432)` |
| mysql | `mysql:8.4` | `Command(mysql -h 127.0.0.1 -u <user> -p<password> -e "SELECT 1")` and `ListeningPort(3306)` |
| kafka | `apache/kafka:4.1.1` | `LogMessage("Kafka Server started")` |
| s3 (`s3mock`) | `adobe/s3mock:4.x` | `Http(GET /, 9090, 200-299)` |
| s3 (`rustfs`) | `rustfs/rustfs:1.x` | `Http(GET /health/ready, 9000, 200-299)` |
| nginx | `nginx:1.29-alpine` | `Http(GET /, 80, any status)` |
| spark | `apache/spark:4.0.1` | `LogMessage("Spark Connect server started")` and `ListeningPort(15002)` |

PostgreSQL and MySQL check over TCP inside the container. During init, both images run a temporary
server without TCP, so a TCP check passes only on the final server, after the init scripts.
testcontainers-java waits for a log line two times for PostgreSQL. A command does not depend on the
log text or the locale, which is a deliberate difference.

### KAF-1. Kafka advertised listeners

Kafka must advertise the mapped port, which is known only after start. The module uses the starter
script method of testcontainers-java and testcontainers-go:

1. The command is `sh -c 'while [ ! -f /tc-start.sh ]; do sleep 0.1; done; exec sh /tc-start.sh'`.
2. After start, the runtime reads the mapped port of `9092/tcp`.
3. The module writes `/tc-start.sh` with `KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://<host>:<port>,BROKER://<alias or container name>:9093` and runs the image entrypoint, through the copy into a running container
   (core/container-lifecycle).

Listeners: `PLAINTEXT` on 9092 for the host, `BROKER` on 9093 between brokers and other containers,
`CONTROLLER` on 9094. The module owns `KAFKA_LISTENERS`, `KAFKA_ADVERTISED_LISTENERS`,
`KAFKA_PROCESS_ROLES`, `KAFKA_NODE_ID`, `KAFKA_CONTROLLER_QUORUM_VOTERS` and
`KAFKA_LISTENER_SECURITY_PROTOCOL_MAP`, and rejects them from callers.

This needs a module hook between "started" and "wait". The core gives a request an optional
`after_start` step that receives the started container and runs before the wait strategy.

### S3-1. S3 backends

MinIO stopped publishing free community images in October 2025, and its repository is archived. The
module therefore offers two backends:

- `s3mock` (default): built for tests, creates initial buckets from an environment variable, accepts
  any credentials. Testcontainers for Go has a module for it.
- `rustfs`: an Apache-2.0 S3 server that checks credentials (`RUSTFS_ACCESS_KEY`,
  `RUSTFS_SECRET_KEY`) and has `/health/ready` on port 9000. `/health` succeeds before the S3 API
  answers, so the module waits for `/health/ready`.

The request is typestate: `S3MockRequest` has `with_initial_buckets` and `RustFsRequest` has
`with_credentials`. Both convert to a `ContainerRequest`, and both give the same `S3Connection`.
Initial buckets on RustFS need a signed S3 request (SigV4), which needs SHA-256 and HMAC. That is a
later change.

Alternatives: LocalStack (its community image now needs an account token), MinIO through the
Chainguard rebuild (a third-party rebuild of an archived project), and Garage or SeaweedFS (made for
long-running clusters, slow to start).

### NGX-1. NGINX content

Content files are copied before start under `/usr/share/nginx/html`. A configuration replaces
`/etc/nginx/conf.d/default.conf`. `WebPath` is a parsed relative path that has no empty, `.` or `..`
segment, so a caller cannot write outside the web root.

### SPK-1. Spark Connect

The command runs `/opt/spark/sbin/start-connect-server.sh --master local[*]` with
`SPARK_NO_DAEMONIZE=true`, so the server is the main process and its log goes to the container
output. Each configuration entry becomes `--conf key=value`. The acceptance test uses the REST API of
the Spark UI, because MoonBit has no Spark Connect client.

### TEST-1. Tests with real Docker

- Pure packages: unit tests beside the code, on four targets, in the normal `mise run test`.
- `tests/` (`moonrockz/testcontainers-tests`, not published): `core-laws` for the parsers,
  `core-acceptance` for the scenarios that need no Docker Engine (moonspec feature files),
  `core-docker-acceptance` and one `<module>-acceptance` for each module for the scenarios that need
  one. The acceptance packages are native only.
- moonspec steps are synchronous, and a Docker scenario needs async calls. So each Docker scenario is
  an `async test` with the scenario name, and pure scenarios use moonspec feature files.
- A package that needs Docker has the line `// Needs a Docker Engine` in its `moon.pkg`.
  `mise run test` skips it and `mise run test:docker` runs it. When no Docker endpoint answers, a
  Docker test prints `skipped: Docker is not available` and returns.
- CI: a new job `docker` on `ubuntu-latest`, which has Docker, runs `mise run test:docker`. A
  variable `TESTCONTAINERS_REQUIRE_DOCKER=true` in CI turns a skip into a failure, so CI cannot pass
  without Docker.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The C stub is the only C code, and Windows has no Unix sockets in the same form | Windows named pipes are out of scope. The stub compiles only on non-Windows native; the `windows` CI job checks the pure packages only. |
| Image tags change or are removed | Each module pins a tag and lists it in its README. Renovate can bump the tags. A test checks that the README and the code name the same tag. |
| Docker Desktop accepts connections before the process listens | Each module uses a product-level wait strategy (MODS-1), not only a port. |
| Images are large (Spark is about 1 GB), so CI is slow | The `docker` job runs in parallel with the others and caches nothing it cannot verify. Spark scenarios run in one scenario group. |
| S3Mock is not a full S3 implementation | The `rustfs` backend exists for tests that need authentication. The README says which backend to use for what. |
| The S3Mock environment variable for initial buckets changed between major versions | Task 11.1 confirms the variable name for the pinned tag with an acceptance test. |
| Ryuk needs access to the Docker socket, which some rootless setups do not give | `TESTCONTAINERS_RYUK_DISABLED` and the socket override work as in other languages, and the reaper error names them. |

## Migration Plan

No users exist. Version 0.0.0 stays unpublished until all task groups are complete. The first release
is 0.1.0 for all seven modules. Rollback before publication is a revert. After publication,
mooncakes.io versions are permanent, and a fix needs a new version.

## Open Questions

- Which exact patch tags to pin. Tasks 9 to 14 pick the newest patch of the majors in MODS-1 and
  record them in each README. This does not change the specs, because the specs name the pinned tag
  through the README.
