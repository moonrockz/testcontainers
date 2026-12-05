# Testcontainers for MoonBit

These terms name the parts of the model. They follow the terms that
[Testcontainers](https://testcontainers.com) uses in its other languages. A MoonBit difference is
stated with the term.

## Language

**Container request**:
An immutable description of a container to start: the image, the exposed ports, the environment,
the command, the files to copy, the labels and the wait strategy. A request does no I/O.
_Avoid_: Container definition, container spec

**Container**:
A running container that a request started. It knows its identifier, its host and its mapped ports,
and it can run commands, give its logs and stop.
_Avoid_: Instance

**Container module**:
A published module, such as `moonrockz/testcontainers-postgres`, that gives a typed request and
typed connection details for one product.
_Avoid_: Plugin, preset

**Image reference**:
The name of an image with its registry, repository and tag or digest, such as `postgres:17-alpine`.

**Exposed port**:
A port and protocol inside the container, such as `5432/tcp`, that Docker publishes to the host.

**Mapped port**:
The port on the host that Docker gives to an exposed port when the container starts. It is
different for each container.
_Avoid_: Host port, random port

**Container host**:
The host name or address at which a test reaches mapped ports. It is not always `localhost`, for
example with a remote Docker daemon.

**Wait strategy**:
A rule that tells when a started container is ready for a test: a port that accepts connections,
a log message, an HTTP response, a healthy health check or a command that succeeds. Each has a
timeout.
_Avoid_: Readiness probe, health check (a health check is one kind of wait strategy)

**Docker endpoint**:
The address of the Docker Engine API: a Unix socket, a Windows named pipe or a TCP URL, found
from `DOCKER_HOST`, the Testcontainers properties or the default socket paths.

**Engine client**:
The code that sends Docker Engine API requests to a Docker endpoint and decodes the answers.

**Session**:
One test process. Each container and network that it creates has the label of the session.

**Resource reaper**:
The Ryuk container (`testcontainers/ryuk`) that removes the containers, networks and volumes of a
session when the session ends, also when the test process stops without cleanup.
_Avoid_: Garbage collector, janitor

**Connection details**:
The typed values that a container module gives for a running container, such as a connection URL,
a user and a password, or the bootstrap servers.
