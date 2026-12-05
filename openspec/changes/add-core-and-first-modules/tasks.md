# Tasks

## 1. Test workspace and Docker CI job

Beads: `testcontainers-3td.1`

- [x] 1.1 Add the unpublished module `tests` (`moonrockz/testcontainers-tests`) to `moon.work` with `moonrockz/moonspec` and `moonrockz/expect`, and verify `mise run validate:packages` passes.
- [ ] 1.2 Add the mise task `test:docker`, which runs the native acceptance packages under `tests/`, and the CI job `docker` on `ubuntu-latest` with `TESTCONTAINERS_REQUIRE_DOCKER=true`; add the job to `ci-ok` and verify the job runs on a pull request.

## 2. Domain types and container requests

Beads: `testcontainers-3td.2`

- [x] 2.1 Add `ImageReference`, `ExposedPort`, `Protocol`, `EnvName`, `LabelKey`, `ContainerPath`, `FileMode`, `NetworkAlias` and `Duration` with smart constructors and typed `suberror`s, and verify unit tests on four targets test each rule on each side of its limit (core/container-requests, core/networks).
- [x] 2.2 Add `ContainerRequest` with immutable builder methods, `PullPolicy` and the reserved-label check, and verify the tests for "Immutable requests" and "Reserved label" pass on four targets.
- [x] 2.3 Add property laws in `tests/core-laws/` for the image reference and port parsers (parse of a printed value gives the same value), with explicit seeds, and verify `mise run test` passes.
- [x] 2.4 Document requests in `pkgs/testcontainers/README.mbt.md` with `mbt check` examples and verify `moon check` runs them.

## 3. Engine API messages and HTTP/1.1 codec

Beads: `testcontainers-3td.3`

- [x] 3.1 Add the `engine` package with an incremental HTTP/1.1 response decoder (Content-Length and chunked bodies) and a request encoder, and verify fixture tests on four targets, including split reads at each byte position.
- [x] 3.2 Add the Docker stream frame decoder and the tar writer, and verify fixture tests on four targets, including a tar archive that `tar -t` lists in a native test.
- [x] 3.3 Add the JSON values and codecs for ping, image create progress, container create, inspect, exec create and inspect, network create, and error bodies, for Engine API v1.44, and verify decode tests with recorded Docker responses.

## 4. Endpoint discovery and transport

Beads: `testcontainers-3td.4`

- [x] 4.1 Add `Endpoint` parsing and the pure endpoint-order function that takes the environment, the properties text and the existing socket paths as inputs, and verify each scenario of core/docker-endpoint on four targets.
- [x] 4.2 Add the `runtime` package (native only, with the reason in `moon.pkg`), the Unix-socket C stub with `RawFdStream`, and the TCP transport, and verify a native test that pings Docker through each endpoint kind.
- [x] 4.3 Add `DockerNotAvailable` reporting and verify the "Nothing found" and "Engine does not answer" scenarios in `tests/core-acceptance/`.

## 5. Container lifecycle

Beads: `testcontainers-3td.5`

- [x] 5.1 Add image pull with the pull policy, create with labels and ports, copy before start, start and inspect of mapped ports and host, and verify the "Start a container" scenarios in `tests/core-docker-acceptance/`.
- [x] 5.2 Add exec, logs, copy into a running container, stop and remove, and the removed state, and verify the "Run a command", "Logs", "Copy files" and "Use after stop" scenarios.
- [x] 5.3 Add `with_container` with cleanup on success, error and cancellation, the start-failure cleanup with the failed step and last log lines, and the `after_start` hook, and verify the "Scoped use" and "Start failures" scenarios.
- [x] 5.4 Document the lifecycle in the core README and verify the examples compile.

## 6. Wait strategies

Beads: `testcontainers-3td.6`

- [x] 6.1 Add `WaitStrategy` and the pure decision function over observations, and verify unit tests on four targets for each strategy, `AllOf`, the timeout and the exit case.
- [x] 6.2 Add the probes and the wait loop in the runtime, with the default wait, and verify each scenario of core/wait-strategies in `tests/core-docker-acceptance/` with small images (`alpine`, `nginx`).

## 7. Sessions, the resource reaper and networks

Beads: `testcontainers-3td.7`

- [x] 7.1 Add `Session` with the identifier, the labels and `with_session`, and verify the "Session labels" and "Two sessions" scenarios.
- [x] 7.2 Add the Ryuk start, the filter registration and the settings from the environment, and verify the "Reaper registered", "Reaper disabled" and "No acknowledgement" scenarios.
- [ ] 7.3 Add a native test that starts a child process with a session, kills it, and checks that Ryuk removes its container, and verify it passes in the `docker` CI job.
- [x] 7.4 Add `Network` and network attachments with aliases, and verify the "Reach by alias" and "Network removed" scenarios.

## 8. Shared module checks

Beads: `testcontainers-3td.8`

- [x] 8.1 Add a test helper in `tests/` that checks that a module README names the same image tag as the module code, and verify it fails when the two differ.

## 9. PostgreSQL module

Beads: `testcontainers-3td.9`

- [x] 9.1 Add `PostgresRequest`, its settings types, init scripts and `PostgresConnection` with the percent-encoded URL, pin the newest `postgres:18` Alpine patch tag, and verify unit tests on four targets.
- [x] 9.2 Add `run` and `with_postgres` and verify each scenario of modules/postgres in `tests/postgres-acceptance/`.
- [x] 9.3 Document the module and its image tag in its README and verify the examples compile.

## 10. MySQL module

Beads: `testcontainers-3td.10`

- [ ] 10.1 Add `MysqlRequest`, the root-user rule, init scripts and `MysqlConnection`, pin the newest `mysql:8.4` patch tag, and verify unit tests on four targets.
- [ ] 10.2 Add `run` and `with_mysql` and verify each scenario of modules/mysql in `tests/mysql-acceptance/`.
- [ ] 10.3 Document the module and its image tag in its README and verify the examples compile.

## 11. S3 module

Beads: `testcontainers-3td.11`

- [ ] 11.1 Confirm the initial-bucket environment variable and the health path of the pinned `adobe/s3mock` tag, and the health path of the pinned `rustfs/rustfs` tag, with a native test against each image.
- [ ] 11.2 Add `S3MockRequest`, `RustFsRequest`, `BucketName`, `SecretKey` and `S3Connection`, and verify unit tests on four targets for the bucket and key rules.
- [ ] 11.3 Add `run` and `with_s3` for both backends and verify each scenario of modules/s3 in `tests/s3-acceptance/`, with S3 requests sent from the test as plain HTTP (S3Mock accepts unsigned requests).
- [ ] 11.4 Document the backends, when to use each, and the image tags in the README, and verify the examples compile.

## 12. NGINX module

Beads: `testcontainers-3td.12`

- [ ] 12.1 Add `NginxRequest`, `WebPath`, content files and the server configuration, pin the newest `nginx:1.29` Alpine patch tag, and verify unit tests on four targets for the path rules.
- [ ] 12.2 Add `run` and `with_nginx` and verify each scenario of modules/nginx in `tests/nginx-acceptance/`.
- [ ] 12.3 Document the module and its image tag in its README and verify the examples compile.

## 13. Kafka module

Beads: `testcontainers-3td.13`

- [ ] 13.1 Add `KafkaRequest`, the reserved-setting check and `KafkaConnection`, pin the newest `apache/kafka` 4.x patch tag, and verify unit tests on four targets.
- [ ] 13.2 Add the starter script with the `after_start` hook, `run` and `with_kafka`, and verify each scenario of modules/kafka in `tests/kafka-acceptance/`, including the network listener from a second container.
- [ ] 13.3 Document the module, the two listeners and the image tag in its README and verify the examples compile.

## 14. Spark module

Beads: `testcontainers-3td.14`

- [ ] 14.1 Add `SparkRequest`, `SparkConfKey` and `SparkConnection`, pin the newest `apache/spark` 4.x patch tag, and verify unit tests on four targets.
- [ ] 14.2 Add `run` and `with_spark` and verify each scenario of modules/spark in `tests/spark-acceptance/` through the Spark UI REST API.
- [ ] 14.3 Document the module and its image tag in its README and verify the examples compile.

## 15. Integration check

Beads: `testcontainers-3td.15`

- [ ] 15.1 Run `mise run check` and `mise run test:docker` on Linux and macOS with Docker, and verify `docker ps -a --filter label=org.testcontainers` lists nothing after the runs.
- [ ] 15.2 Update the root README status and module table, and verify `mise run validate` and `mise run openspec:validate` pass.

## Workflow follow-up

- Follow AGENTS.md for review, archive, Beads closure and release approval.
- Archive the change with `openspec-archive-change` after review, then release 0.1.0.
