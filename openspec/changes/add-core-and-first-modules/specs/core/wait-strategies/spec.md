# Spec Delta

## Purpose

Decides when a started container is ready for a test. A container whose process runs is not always
ready: a database can still run its init scripts. Each strategy polls until it succeeds, the
container exits or the timeout ends.

## ADDED Requirements

### Requirement: Listening port
WHEN a container has a listening-port wait strategy, the library SHALL treat the container as ready when a TCP connection from the test host to the mapped port of the given exposed port succeeds.

#### Scenario: Port opens late
- **WHEN** the process in the container opens port 8080 after 3 seconds and the timeout is 60 seconds
- **THEN** the wait succeeds after the port opens

### Requirement: Log message
WHEN a container has a log-message wait strategy, the library SHALL treat the container as ready when the standard output and the standard error together contain the given text at least the given number of times. The default count SHALL be 1.

#### Scenario: Second occurrence
- **WHEN** the strategy waits for `ready to accept connections` 2 times and the text appears 1 time
- **THEN** the container is not ready yet

### Requirement: HTTP response
WHEN a container has an HTTP wait strategy, the library SHALL send a GET request for the given path to the mapped port of the given exposed port, and SHALL treat the container as ready when the response status is in the accepted set. The default accepted set SHALL be 200 to 299.

#### Scenario: Not ready status
- **WHEN** the server answers 503 and the accepted set is the default
- **THEN** the library sends the request again after the poll interval

### Requirement: Health check
WHEN a container has a health-check wait strategy, the library SHALL treat the container as ready when the Docker health status of the container is `healthy`. WHEN the image and the request have no health check, the library SHALL stop with a typed error that says that the container has no health check.

#### Scenario: Becomes healthy
- **WHEN** the health status changes from `starting` to `healthy`
- **THEN** the wait succeeds

#### Scenario: No health check
- **WHEN** the image has no health check and the request does not add one
- **THEN** the start fails with a no-health-check error

### Requirement: Command success
WHEN a container has a command wait strategy, the library SHALL run the command in the container and SHALL treat the container as ready when the command exits with code 0.

#### Scenario: Command fails first
- **WHEN** the command exits with code 1 two times and then with code 0
- **THEN** the wait succeeds after the third run

### Requirement: All of
WHEN a container has an all-of wait strategy, the library SHALL treat the container as ready only when each of its strategies succeeds, and SHALL apply the timeout of the all-of strategy to all of them together.

#### Scenario: One part is not ready
- **WHEN** the port strategy succeeds and the log strategy does not succeed before the timeout
- **THEN** the start fails with a not-ready error that names the log strategy

### Requirement: Timeout and exit
Each wait strategy SHALL have a startup timeout, with a default of 60 seconds. WHEN the timeout ends, or the container exits, before the strategy succeeds, the library SHALL stop with a typed not-ready error that names the strategy, the elapsed time and, when the container exited, its exit code.

#### Scenario: Timeout
- **WHEN** the timeout is 2 seconds and the log text never appears
- **THEN** the start fails after about 2 seconds with a not-ready error that names the log strategy

### Requirement: No wait strategy
WHEN a request has no wait strategy and exposes at least one port, the library SHALL wait for the first exposed port to listen. WHEN the request exposes no port, the library SHALL treat the container as ready when it runs.

#### Scenario: Default wait
- **WHEN** a request exposes `80/tcp` and has no wait strategy
- **THEN** the library waits until `80/tcp` listens
