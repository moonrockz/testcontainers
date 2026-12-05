# Spec Delta

## Purpose

Makes sure that a test run leaves no containers, networks or volumes, also when the test process
stops without cleanup. It uses the labels and the Ryuk reaper (`testcontainers/ryuk`) that the other
Testcontainers languages use, so their tools and their Ryuk images work the same.

## ADDED Requirements

### Requirement: Session labels
WHEN the library creates a container or a network, the library SHALL add the labels `org.testcontainers=true`, `org.testcontainers.lang=moonbit`, `org.testcontainers.version` with the library version, and `org.testcontainers.session-id` with the identifier of the session.

#### Scenario: Labels on a container
- **WHEN** a container starts in a session
- **THEN** its labels include `org.testcontainers.session-id` with the session identifier and `org.testcontainers.lang=moonbit`

### Requirement: Session identifier
The library SHALL give each session a random identifier of 32 lower-case hexadecimal characters, and SHALL not reuse it for another session.

#### Scenario: Two sessions
- **WHEN** a process starts two sessions
- **THEN** the two identifiers are different

### Requirement: Reaper start
WHEN a session starts and the reaper is not disabled, the library SHALL start one Ryuk container for the session with the Docker socket mounted, SHALL register the label filter of the session with it, and SHALL keep the connection to it open until the session ends.

#### Scenario: Reaper registered
- **WHEN** a session starts with the reaper enabled
- **THEN** a Ryuk container runs and has acknowledged the filter `label=org.testcontainers.session-id=<session identifier>`

#### Scenario: Process stops without cleanup
- **WHEN** the test process stops before the session ends
- **THEN** Ryuk removes the containers and networks that have the label of the session

### Requirement: Reaper settings
The library SHALL disable the reaper WHEN `TESTCONTAINERS_RYUK_DISABLED` is `true`, SHALL use the image of `TESTCONTAINERS_RYUK_CONTAINER_IMAGE` when it is set, SHALL run Ryuk privileged WHEN `TESTCONTAINERS_RYUK_CONTAINER_PRIVILEGED` is `true`, and SHALL mount the socket path of `TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE` when it is set.

#### Scenario: Reaper disabled
- **WHEN** `TESTCONTAINERS_RYUK_DISABLED` is `true`
- **THEN** the session starts no Ryuk container, and scoped use still removes each container

### Requirement: Reaper failure
WHEN the Ryuk container does not start or does not acknowledge the filter within its timeout, the library SHALL stop the session start with a typed reaper error that says how to disable the reaper.

#### Scenario: No acknowledgement
- **WHEN** Ryuk does not send `ACK` within 10 seconds
- **THEN** the session start fails with a reaper error that names `TESTCONTAINERS_RYUK_DISABLED`

### Requirement: Session end
WHEN a session scope ends, the library SHALL remove each container and network that the session created and that still exists, and SHALL then close the connection to Ryuk.

#### Scenario: Leftover container
- **WHEN** a container of the session still runs when the session scope ends
- **THEN** the library removes it before the scope gives its result
