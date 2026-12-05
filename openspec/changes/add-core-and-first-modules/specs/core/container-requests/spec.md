# Spec Delta

## Purpose

A container request is an immutable description of a container to start. Each part is parsed when
it enters the request, so a request that exists is valid, and starting it cannot fail because of a
malformed value.

```text
ContainerRequest(image=postgres:18-alpine)
  .with_exposed_port(5432/tcp)
  .with_env(POSTGRES_PASSWORD=test)
  .with_wait(ListeningPort(5432/tcp), timeout=60s)
```

## ADDED Requirements

### Requirement: Image references
WHEN a caller gives an image reference as text, the library SHALL parse it into registry, repository, and tag or digest, SHALL use the tag `latest` when no tag and no digest is given, and SHALL reject an empty text, upper-case repository letters, or a malformed tag or digest with a typed error that names the input.

#### Scenario: Short name
- **WHEN** the text is `nginx`
- **THEN** the repository is `nginx` and the tag is `latest`

#### Scenario: Registry, repository and tag
- **WHEN** the text is `ghcr.io/acme/app:1.2`
- **THEN** the registry is `ghcr.io`, the repository is `acme/app` and the tag is `1.2`

#### Scenario: Digest
- **WHEN** the text is `postgres@sha256:` followed by 64 lower-case hexadecimal digits
- **THEN** the reference has that digest and no tag

#### Scenario: Upper-case repository
- **WHEN** the text is `Postgres:18`
- **THEN** the parse fails with an image reference error that names `Postgres:18`

### Requirement: Exposed ports
WHEN a caller gives an exposed port, the library SHALL accept a port number from 1 to 65535 with the protocol `tcp`, `udp` or `sctp`, SHALL use `tcp` when no protocol is given, and SHALL reject other values with a typed error.

#### Scenario: Default protocol
- **WHEN** the text is `5432`
- **THEN** the exposed port is `5432/tcp`

#### Scenario: Limits
- **WHEN** the port numbers are 0, 1, 65535 and 65536
- **THEN** 1 and 65535 are accepted, and 0 and 65536 fail with a port error

#### Scenario: Unknown protocol
- **WHEN** the text is `53/icmp`
- **THEN** the parse fails with a port error that names `icmp`

### Requirement: Environment and labels
The library SHALL accept an environment variable name that is not empty and contains no `=` and no NUL character, and a label key that is not empty. WHEN a caller sets a label key that starts with `org.testcontainers`, the library SHALL reject it, because the library owns those labels.

#### Scenario: Name with equals sign
- **WHEN** the environment variable name is `A=B`
- **THEN** the request is not changed and the call fails with an environment name error

#### Scenario: Reserved label
- **WHEN** the label key is `org.testcontainers.session-id`
- **THEN** the call fails with a reserved label error

### Requirement: Immutable requests
WHEN a caller adds a part to a container request, the library SHALL return a new request and SHALL leave the earlier request unchanged.

#### Scenario: Two requests from one base
- **WHEN** a caller adds the environment variable `A=1` to a base request, and then adds `A=2` to the same base request
- **THEN** the first result has `A=1`, the second result has `A=2`, and the base request has no `A`

### Requirement: Request contents
A container request SHALL hold the image reference, the exposed ports, the environment, the command, the entrypoint, the labels, the files to copy before start, the network attachments, the pull policy, the wait strategy and an optional health check, and SHALL give each one back to the caller unchanged.

#### Scenario: Files to copy
- **WHEN** a caller adds the bytes of `init.sql` with the container path `/docker-entrypoint-initdb.d/init.sql` and the file mode `0644`
- **THEN** the request lists that file with that path, mode and content

### Requirement: Health check
A container request SHALL accept a health check with a command, an interval of at least 10 milliseconds and 1 to 100 retries, and the library SHALL give it to the Docker Engine in place of the health check of the image. The default interval SHALL be 1 second and the default retries SHALL be 3.

#### Scenario: Health check limits
- **WHEN** a caller makes a health check with 0 retries
- **THEN** the library stops with a typed error that names the value 0

### Requirement: Pull policy
The library SHALL support the pull policies `if-missing`, which pulls the image only when the Docker Engine does not have it, and `always`. The default SHALL be `if-missing`.

#### Scenario: Default policy
- **WHEN** a caller makes a request and sets no pull policy
- **THEN** the pull policy of the request is `if-missing`
