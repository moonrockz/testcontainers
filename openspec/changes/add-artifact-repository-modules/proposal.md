# Proposal

## Why

Build tools, package publishers and deployment scripts talk to an artifact repository. A MoonBit
developer who tests such code must use a shared repository server, which tests can change and which
leaks state between runs, or mock the repository protocol, which does not find protocol errors.

The first change, `add-core-and-first-modules`, gives the core library and six service modules. This
change adds two artifact repository modules on that core: JFrog Artifactory and
[OpenArtifact](https://github.com/openartifact/openartifact), a self-hosted repository server under the
AGPL.

Example: a test starts `OpenArtifactRequest().with_repository(RepositoryName("libs"), Maven)`, gets
the base URL, the admin credentials and an access token, publishes to `<base URL>/repos/libs/`, and
the module removes the server and its database when the test scope ends.

## What Changes

- Add the module `moonrockz/testcontainers-artifactory`, with two backends:
  - `ArtifactoryOssRequest`: JFrog Artifactory OSS (`releases-docker.jfrog.io/jfrog/artifactory-oss`),
    for Maven, Gradle, Ivy, SBT and generic repositories.
  - `ArtifactoryJcrRequest`: JFrog Container Registry (`releases-docker.jfrog.io/jfrog/artifactory-jcr`),
    for Docker and Helm registries.
  - Artifactory 7 starts only with PostgreSQL, so each backend starts a PostgreSQL container and the
    server on a new network, and removes them together.
  - Both give the base URL, the REST API URL and the admin credentials.
- Add the module `moonrockz/testcontainers-openartifact`:
  - It starts a PostgreSQL container and an OpenArtifact container on a new network, and removes the
    two containers and the network together.
  - It sets the admin password and creates the hosted repositories of the request when the server is
    ready.
  - It gives the base URL, the admin credentials, an access token and the URL of each repository.
- Add acceptance tests in `tests/artifactory-acceptance/` and `tests/openartifact-acceptance/`, and
  register both modules in the workspace, the version check and the release scripts.

Out of scope:

- Repository creation on Artifactory. The free editions do not have the repository REST API that the
  commercial editions have. Tests use the repositories that the image creates at first start.
- A custom Artifactory admin password. The image reads it only from a file that the `artifactory` user
  must own, and the core cannot set a file owner yet.
- Licenses, Artifactory Pro features, high availability, and a database that the caller gives in place
  of the PostgreSQL container that each module starts.
- OpenArtifact proxy and group repositories, SSO, scanners, external blob storage and the worker role.
- Package-format clients. The modules give URLs and credentials; a test brings its own client.

## Capabilities

### New Capabilities

- `modules/artifactory`: The Artifactory OSS and JCR containers and their connection details.
- `modules/openartifact`: The OpenArtifact server, its PostgreSQL database, its initial repositories
  and its connection details.

### Modified Capabilities

None. The modules use the core capabilities of `add-core-and-first-modules` as they are.

## Tracking

Beads epic `testcontainers-qdu`, with one child task per task group (`testcontainers-qdu.1` to `.5`).

## Impact

- New published modules: `moonrockz/testcontainers-artifactory` and
  `moonrockz/testcontainers-openartifact`, each with a pure package and a native `runtime` package.
- `moonrockz/testcontainers-openartifact` depends on `moonrockz/testcontainers-postgres`.
- Workspace files: `moon.work`, `tests/moon.mod`, `scripts/versions.mbtx`, `scripts/publish.mbtx`,
  `scripts/release.mbtx`, `README.md` and `tests/README.md`.
- CI: the `docker` job pulls three more images. The Artifactory images are about 5 GB each and start
  in minutes, so the job takes longer.
- The change is stacked on `add-core-and-first-modules`. It lands after that change.
