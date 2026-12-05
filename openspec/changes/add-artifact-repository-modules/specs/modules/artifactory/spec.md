# Spec Delta

## Purpose

Starts a JFrog Artifactory server for a test, in the OSS edition (Maven, Gradle, Ivy, SBT and generic
repositories) or the JFrog Container Registry edition (Docker and Helm registries), with the
PostgreSQL database that Artifactory 7 needs, and gives its URLs and admin credentials.

```text
network tc-<session>-<n>
  postgres (alias "artifactory-db") <-- artifactory :8082 <-- test host (mapped port)
```

## ADDED Requirements

### Requirement: Artifactory editions
The Artifactory module SHALL support the edition OSS (the `releases-docker.jfrog.io/jfrog/artifactory-oss` image) and the edition JCR (the `releases-docker.jfrog.io/jfrog/artifactory-jcr` image), each with a tag that the module version pins and that its README names, and SHALL expose `8082/tcp` of the server container.

#### Scenario: OSS request
- **WHEN** a caller starts the default OSS request
- **THEN** `GET /artifactory/api/system/version` with the admin credentials reports the license `Artifactory OSS`

#### Scenario: JCR request
- **WHEN** a caller starts a JCR request that accepts the JFrog EULA
- **THEN** `GET /artifactory/api/system/version` with the admin credentials reports the license `JFrog Container Registry`

### Requirement: Artifactory database
The Artifactory module SHALL start a PostgreSQL container with the image of the PostgreSQL module, SHALL connect it to the server container through a new network, and SHALL configure the server to use it.

#### Scenario: Database in use
- **WHEN** an Artifactory container is ready
- **THEN** the PostgreSQL container of the request runs on the same network as the server container

### Requirement: Artifactory secrets
The Artifactory module SHALL give each server container a new random master key and a new random join key, so that the caller does not have to set them and no two servers share keys.

#### Scenario: Two servers
- **WHEN** a caller starts two Artifactory containers
- **THEN** their master keys differ

### Requirement: Artifactory readiness
The Artifactory module SHALL treat the server as ready when `GET /artifactory/api/system/ping` answers with status 200, and SHALL wait for it at least 5 minutes before it raises a not-ready error.

#### Scenario: Ready
- **WHEN** the ping request answers with status 200
- **THEN** the module gives the container

#### Scenario: Server does not start in time
- **WHEN** the ping request does not answer with status 200 before the startup timeout
- **THEN** the start fails with a not-ready error that holds the last log lines, and the module removes both containers and the network

### Requirement: JCR license agreement
The Artifactory module SHALL start a JCR server only when the caller states that it accepts the JFrog EULA, and SHALL then accept the EULA on the server before it gives the container. WHEN the caller did not state it, the module SHALL fail before it starts any container, with an error that names the JFrog EULA.

#### Scenario: EULA not accepted
- **WHEN** a caller starts a JCR request without the EULA acceptance
- **THEN** the call fails with an EULA error and no container starts

#### Scenario: EULA accepted
- **WHEN** a caller starts a JCR request with the EULA acceptance
- **THEN** an upload to `example-repo-local` with the admin credentials succeeds when the container is ready

### Requirement: Artifactory connection details
WHEN an Artifactory container runs, the module SHALL give the base URL `http://<host>:<mapped port>`, the REST API URL `<base URL>/artifactory/api`, the admin user `admin`, the admin password `password` and the URL `<base URL>/artifactory/example-repo-local/` of the repository that the image creates.

#### Scenario: Base URL
- **WHEN** the mapped port of `8082/tcp` is 49700 on a local Unix socket endpoint
- **THEN** the base URL is `http://localhost:49700` and the REST API URL is `http://localhost:49700/artifactory/api`

#### Scenario: Upload and download
- **WHEN** a client uploads `hello` to `a/b.txt` in the repository URL with the admin credentials of an OSS container
- **THEN** a download of `a/b.txt` from the repository URL gives `hello`

### Requirement: Artifactory cleanup
The Artifactory module SHALL remove the server container, the PostgreSQL container and the network when the caller stops the container or the scope of the container ends, also when the scope ends with an error.

#### Scenario: Scope ends with an error
- **WHEN** the body of the scope raises an error
- **THEN** no container or network of the Artifactory request remains, and the error reaches the caller
