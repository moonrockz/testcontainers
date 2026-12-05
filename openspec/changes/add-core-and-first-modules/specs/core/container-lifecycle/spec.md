# Spec Delta

## Purpose

Turns a container request into a running container, gives what a test needs to reach it, and
removes it. Scoped use makes sure that a container is removed when the scope ends, also when the
test fails.

```text
request --pull? --> create --> copy files --> start --> wait --> running container
                                                                  |  host, mapped ports,
                                                                  |  exec, logs, copy
scope ends (success or failure) -------------------------------> stop --> remove
```

## ADDED Requirements

### Requirement: Start a container
WHEN a caller starts a container request, the library SHALL pull the image as the pull policy requires, create the container with the request contents and the session labels, copy the request files into it, start it, wait for its wait strategy, and give a running container.

#### Scenario: Start with a missing image
- **WHEN** the Docker Engine does not have `nginx:1.29-alpine` and a caller starts a request for it with the policy `if-missing`
- **THEN** the library pulls the image, starts the container and gives a running container

#### Scenario: Files are present at start
- **WHEN** the request copies `/usr/share/nginx/html/index.html`
- **THEN** the file exists in the container before its entrypoint runs

### Requirement: Start failures
WHEN a pull, a create, a copy or a start fails, or the wait strategy does not succeed, the library SHALL remove the container if it was created, and SHALL stop with a typed error that names the image and the step that failed.

#### Scenario: Image does not exist
- **WHEN** a caller starts a request for `acme/does-not-exist:1`
- **THEN** the library stops with a pull error that names `acme/does-not-exist:1` and gives the message of the Docker Engine

#### Scenario: Container exits during wait
- **WHEN** the container exits with code 1 before its wait strategy succeeds
- **THEN** the library removes the container and stops with a not-ready error that gives the exit code and the last log lines

### Requirement: Mapped ports and host
WHEN a container runs, the library SHALL give the container host and, for each exposed port, the mapped port on the host. WHEN a caller asks for a port that the request did not expose, the library SHALL stop with a typed error that names the port.

#### Scenario: Mapped port
- **WHEN** a request exposes `5432/tcp` and the container runs
- **THEN** the mapped port of `5432/tcp` is the host port that the Docker Engine published for it

#### Scenario: Port not exposed
- **WHEN** a caller asks for the mapped port of `6379/tcp` on a container that exposes only `5432/tcp`
- **THEN** the library stops with a port-not-exposed error that names `6379/tcp`

### Requirement: Run a command
WHEN a caller runs a command in a running container, the library SHALL give the exit code, the standard output and the standard error of the command, as separate values.

#### Scenario: Command output
- **WHEN** a caller runs `sh -c "echo out; echo err >&2; exit 3"`
- **THEN** the exit code is 3, the standard output is `out\n` and the standard error is `err\n`

### Requirement: Logs
WHEN a caller asks for the logs of a container, the library SHALL give the standard output and the standard error that the container wrote, each as a separate value.

#### Scenario: Read logs
- **WHEN** the container wrote `ready` to standard output
- **THEN** the standard output of the logs contains `ready`

### Requirement: Copy files into a running container
WHEN a caller copies bytes to a path in a running container, the library SHALL write them at that path with the given file mode.

#### Scenario: Copy after start
- **WHEN** a caller copies `hello` to `/tmp/greeting.txt` with the mode `0644`
- **THEN** `cat /tmp/greeting.txt` in the container gives `hello`

### Requirement: Scoped use
WHEN a caller uses a container in a scope, the library SHALL stop and remove the container and its anonymous volumes when the scope ends, whether the scope succeeds, raises an error or is cancelled, and SHALL give the result or the error of the scope.

#### Scenario: Test fails
- **WHEN** the body of the scope raises an error
- **THEN** the container is removed and the caller gets the error of the body

#### Scenario: Container already gone
- **WHEN** the container was removed by another process before the scope ends
- **THEN** the scope ends without a new error

### Requirement: Explicit stop
WHEN a caller stops a running container outside a scope, the library SHALL stop it, remove it and its anonymous volumes, and SHALL make further operations on it fail with a typed container-removed error.

#### Scenario: Use after stop
- **WHEN** a caller stops a container and then asks for its logs
- **THEN** the call fails with a container-removed error
