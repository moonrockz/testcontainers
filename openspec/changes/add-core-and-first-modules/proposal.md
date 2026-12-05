# Proposal

## Why

MoonBit has no way to run integration tests against real services. A MoonBit developer who writes a
PostgreSQL repository, a Kafka consumer or an S3 uploader must start the service by hand or mock
it. Hand-started services leak between tests, and mocks do not find protocol or SQL errors.

[Testcontainers](https://testcontainers.com) solves this in Java, Go, .NET, Python, Node.js and Rust:
a test asks for a container, the library starts it on a random host port, waits until it is ready,
gives the connection details and removes it after the test. This change brings the same model to
MoonBit, with the first six containers that the team needs.

Example: a test calls `@postgres.run(PostgresRequest())`, gets
`postgres://test:test@localhost:55021/test`, runs its queries, and the container is removed when the
test scope ends, also when the test fails.

## What Changes

- Add the core module `moonrockz/testcontainers`:
  - Find the Docker endpoint from `DOCKER_HOST`, the Testcontainers properties file and the default
    socket paths.
  - Talk to the Docker Engine API over a Unix socket or plain TCP.
  - Describe containers with immutable, validated container requests: image, exposed ports,
    environment, command, labels, files to copy and a wait strategy.
  - Pull images, create, start, inspect, run commands in, read logs of, copy files to, stop and
    remove containers. Give the container host and the mapped port of each exposed port.
  - Wait strategies: listening port, log message, HTTP response, Docker health check, command
    success, and a combination of them, each with a timeout.
  - Scoped use: a container and a session are removed when their scope ends, also on failure.
  - The Ryuk resource reaper and the `org.testcontainers` session labels, so a crashed test process
    leaves no containers.
  - User-defined networks with network aliases.
- Add six container modules, each with a typed request and typed connection details:
  - `moonrockz/testcontainers-postgres`: PostgreSQL, with database, user, password, init scripts and a
    connection URL.
  - `moonrockz/testcontainers-mysql`: MySQL, with database, user, password, init scripts and a
    connection URL.
  - `moonrockz/testcontainers-kafka`: single-node Apache Kafka in KRaft mode, with bootstrap servers for
    the host and for other containers on the same network.
  - `moonrockz/testcontainers-s3`: S3-compatible object storage, with endpoint, region, credentials and
    initial buckets where the backend supports them.
  - `moonrockz/testcontainers-nginx`: NGINX that serves given files and configuration, with a base URL.
  - `moonrockz/testcontainers-spark`: Apache Spark with a Spark Connect server, with an `sc://` URL.
- Add the unpublished workspace module `tests` with acceptance tests that start real containers, and
  a CI job that runs them on a Linux runner with Docker.

## Capabilities

### New Capabilities

- `core/docker-endpoint`: How the library finds and checks the Docker Engine API endpoint.
- `core/container-requests`: The validated, immutable description of a container to start.
- `core/container-lifecycle`: Start, inspect, use, stop and remove containers, with scoped cleanup.
- `core/wait-strategies`: The rules that decide when a started container is ready.
- `core/resource-reaper`: Session labels and the Ryuk reaper that removes the resources of a session.
- `core/networks`: User-defined networks and network aliases for containers.
- `modules/postgres`: The PostgreSQL container and its connection details.
- `modules/mysql`: The MySQL container and its connection details.
- `modules/kafka`: The Apache Kafka container and its bootstrap servers.
- `modules/s3`: The S3-compatible object storage container and its connection details.
- `modules/nginx`: The NGINX container, its content and its base URL.
- `modules/spark`: The Apache Spark container and its Spark Connect URL.

### Modified Capabilities

None. The repository has no specs yet.

## Out of scope

- Docker over TLS (`DOCKER_TLS_VERIFY`, port 2376), Windows named pipes, SSH endpoints and Docker
  contexts. The endpoint finder reports them as not supported.
- Podman, Colima and Rancher Desktop as tested targets. They can work through `DOCKER_HOST`, but CI does
  not test them.
- Docker Compose, image builds from a Dockerfile, reusable containers and private registry
  authentication.
- Database, Kafka, S3 and Spark clients. The modules give connection details and do not open client
  connections to the product.
- Starting containers on the `js`, `wasm` and `wasm-gc` targets.
- Other container modules, such as Redis, MongoDB or LocalStack. They come in later changes.

## Tracking

Beads epic `testcontainers-3td`. Each task group in `tasks.md` has a child task,
`testcontainers-3td.1` to `testcontainers-3td.15`, with the dependencies of the groups.

## Impact

- New published modules: `moonrockz/testcontainers`, `moonrockz/testcontainers-postgres`,
  `moonrockz/testcontainers-mysql`, `moonrockz/testcontainers-kafka`, `moonrockz/testcontainers-s3`,
  `moonrockz/testcontainers-nginx` and `moonrockz/testcontainers-spark`. All have version 0.0.0 now and
  are not published.
- New packages in `moonrockz/testcontainers`: the root package (requests, wait strategies, connection
  values), `engine` (Engine API messages and the HTTP/1.1 codec, pure), and `runtime` (the transport and
  the Docker operations, native only).
- New dependency: `moonbitlang/core/async` (part of the core library) for sockets, file descriptors,
  timers and task groups in the runtime package. A small C stub connects to a Unix socket.
- New unpublished workspace module `tests` and a CI job with Docker.
