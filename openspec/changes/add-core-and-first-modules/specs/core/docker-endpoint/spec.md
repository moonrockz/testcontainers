# Spec Delta

## Purpose

Finds the Docker Engine API endpoint that a test uses, and reports a clear error when no Docker
Engine is available. The order follows the other Testcontainers languages:

1. `DOCKER_HOST` in the environment.
2. `docker.host` in `~/.testcontainers.properties`.
3. The default Unix socket paths: `/var/run/docker.sock`, then `$HOME/.docker/run/docker.sock`,
   then `$HOME/.docker/desktop/docker.sock`.

## ADDED Requirements

### Requirement: Endpoint order
WHEN the library looks for a Docker endpoint, the library SHALL use the first source that gives a value, in this order: the `DOCKER_HOST` environment variable, the `docker.host` property of `~/.testcontainers.properties`, and the default Unix socket paths that exist.

#### Scenario: DOCKER_HOST wins
- **WHEN** `DOCKER_HOST` is `unix:///tmp/docker.sock` and the properties file sets `docker.host` to `tcp://10.0.0.5:2375`
- **THEN** the endpoint is the Unix socket `/tmp/docker.sock`

#### Scenario: Properties file before default sockets
- **WHEN** `DOCKER_HOST` is not set, the properties file sets `docker.host` to `tcp://10.0.0.5:2375` and `/var/run/docker.sock` exists
- **THEN** the endpoint is TCP host `10.0.0.5` port `2375`

#### Scenario: Default socket
- **WHEN** no variable and no property is set, and only `$HOME/.docker/run/docker.sock` exists
- **THEN** the endpoint is the Unix socket `$HOME/.docker/run/docker.sock`

### Requirement: Supported endpoint forms
The library SHALL accept `unix://<absolute path>` and `tcp://<host>:<port>` endpoints. WHEN an endpoint has another scheme, or `DOCKER_TLS_VERIFY` is set to a non-empty value other than `0`, the library SHALL stop with a typed error that names the endpoint and says that the form is not supported.

#### Scenario: Unsupported scheme
- **WHEN** `DOCKER_HOST` is `npipe:////./pipe/docker_engine`
- **THEN** the library stops with an unsupported-endpoint error that names `npipe:////./pipe/docker_engine`

#### Scenario: TLS requested
- **WHEN** `DOCKER_HOST` is `tcp://10.0.0.5:2376` and `DOCKER_TLS_VERIFY` is `1`
- **THEN** the library stops with an unsupported-endpoint error that says TLS is not supported

#### Scenario: Malformed endpoint
- **WHEN** `DOCKER_HOST` is `tcp://10.0.0.5`
- **THEN** the library stops with an endpoint parse error that names the input and says that the port is missing

### Requirement: No Docker Engine
WHEN no source gives an endpoint, or the endpoint does not answer the Engine API ping, the library SHALL stop with a typed Docker-not-available error that lists each source it tried.

#### Scenario: Nothing found
- **WHEN** no variable, no property and no default socket exists
- **THEN** the library stops with a Docker-not-available error that lists `DOCKER_HOST`, `~/.testcontainers.properties` and each default socket path

#### Scenario: Engine does not answer
- **WHEN** the endpoint is a Unix socket that refuses connections
- **THEN** the library stops with a Docker-not-available error that names the socket and the connection failure

### Requirement: Container host
The library SHALL give the container host as the value of `TESTCONTAINERS_HOST_OVERRIDE` when it is set, else as the host of a TCP endpoint, else as `localhost`.

#### Scenario: Override
- **WHEN** `TESTCONTAINERS_HOST_OVERRIDE` is `192.168.1.20`
- **THEN** the container host is `192.168.1.20`

#### Scenario: TCP endpoint
- **WHEN** the endpoint is `tcp://10.0.0.5:2375` and no override is set
- **THEN** the container host is `10.0.0.5`

#### Scenario: Unix socket
- **WHEN** the endpoint is a Unix socket and no override is set
- **THEN** the container host is `localhost`
