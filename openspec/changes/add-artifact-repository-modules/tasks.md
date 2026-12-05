# Tasks

## 1. Workspace and core additions

Beads: assign when the change is approved for implementation.

- [ ] 1.1 Scaffold `pkgs/testcontainers-artifactory` and `pkgs/testcontainers-openartifact` like the other modules (moon.mod, `src/lib.mbt` with the version, both READMEs), and add them to `moon.work`, `tests/moon.mod`, `scripts/versions.mbtx`, `scripts/publish.mbtx` and `scripts/release.mbtx`; verify `mise run validate` passes.
- [ ] 1.2 Add `HttpResponse::headers()` (all headers in order) and an optional `headers` argument on `@runtime.http_request`; verify unit tests on four targets for `headers()` with two `Set-Cookie` headers, and the existing Docker tests.
- [ ] 1.3 Add a helper that starts a server with its own PostgreSQL container on a new network, gives the three resources as one group, removes them in reverse order on `stop` and on a failed start, and tracks them in the session (PAIR-1, PAIR-2); verify a Docker test that starts a group with an alpine server and checks that a failed server start leaves no container or network.

## 2. Artifactory OSS backend

Beads: assign when the change is approved for implementation.

- [ ] 2.1 Add `ArtifactoryOssRequest`, the trait `ArtifactoryRequest`, the server environment (database and random keys from a given byte source), the readiness check with a 5-minute timeout, and `ArtifactoryConnection`; pin `artifactory-oss:7.161.26` and verify unit tests on four targets, including the base URL and REST API URL scenario.
- [ ] 2.2 Add `run` and `with_artifactory` for OSS and verify, in `tests/artifactory-acceptance/`, the scenarios OSS request, Database in use, Upload and download and Scope ends with an error, with one OSS server.
- [ ] 2.3 Verify the scenario Two servers (master keys differ) with a unit test of the environment, and the scenario Server does not start in time with a Docker test that uses a short timeout.

## 3. Artifactory JCR backend

Beads: assign when the change is approved for implementation.

- [ ] 3.1 Probe `artifactory-jcr:7.161.26` and record in design.md the REST route and request that accept the EULA (the owner approved acceptance for test containers).
- [ ] 3.2 Add `ArtifactoryJcrRequest` with `accept_eula()`, the error `EulaNotAccepted` before any container starts, and the EULA acceptance after readiness; verify unit tests on four targets for the request without acceptance.
- [ ] 3.3 Verify, in `tests/artifactory-acceptance/`, the scenarios JCR request, EULA not accepted and EULA accepted, with one JCR server.
- [ ] 3.4 Document both editions, the images, their size and memory use, the default credentials, the PostgreSQL container and the EULA rule in the README; verify the examples compile and a README test checks the pinned tags.

## 4. OpenArtifact module

Beads: assign when the change is approved for implementation.

- [ ] 4.1 Add `OpenArtifactRequest`, `RepositoryName`, `RepositoryFormat`, the admin password rule (at least 12 characters), the server environment (random keys from a given byte source), the readiness check, and `OpenArtifactConnection`; pin `openartifact:0.26.0` and verify unit tests on four targets for the name, password and URL scenarios.
- [ ] 4.2 Add the pure parts of OA-2: cookie parsing from `Set-Cookie` headers, the login, repository and token request bodies, and the answer decoders; verify unit tests on four targets, including a refused repository creation.
- [ ] 4.3 Add `run` and `with_openartifact` with the login, repository creation and token steps after readiness, and verify each scenario of modules/openartifact in `tests/openartifact-acceptance/`.
- [ ] 4.4 Document the module, its images, the PostgreSQL container, the default admin password and the token in the README; verify the examples compile and a README test checks the pinned tags.

## 5. Integration check

Beads: assign when the change is approved for implementation.

- [ ] 5.1 Run `mise run format`, `mise run lint`, `mise run validate`, `mise run test` and `mise run test:docker`, and verify that `docker ps -a --filter label=org.testcontainers` lists nothing after the runs.
- [ ] 5.2 Update the root README module table, and verify that the CI `docker` job passes on the pull request with the new acceptance tests and the leftover check.

## Workflow follow-up

- Follow AGENTS.md for review, archive, Beads closure and release approval.
- Land after `add-core-and-first-modules`; retarget the pull request to `main` when that change merges.
