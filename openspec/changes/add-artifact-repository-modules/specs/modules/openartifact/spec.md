# Spec Delta

## Purpose

Starts an OpenArtifact server with its own PostgreSQL database for a test, creates the hosted
repositories that the test asks for, and gives the base URL, the admin credentials and an access
token. The server and its database live and end together.

```text
network tc-<session>-<n>
  postgres (alias "openartifact-db") <-- openartifact :8080 <-- test host (mapped port)
```

## ADDED Requirements

### Requirement: OpenArtifact defaults
The OpenArtifact module SHALL start the `ghcr.io/openartifact/openartifact` image and the PostgreSQL image of the PostgreSQL module, each with a tag that the module version pins and that its README names, SHALL connect the two containers through a new network, and SHALL expose `8080/tcp` of the OpenArtifact container.

#### Scenario: Default request
- **WHEN** a caller starts the default OpenArtifact request
- **THEN** `GET /health` on the base URL gives status 200 with the database status `ok`

### Requirement: OpenArtifact readiness
The OpenArtifact module SHALL treat the server as ready when its PostgreSQL container is ready and `GET /ready` on the OpenArtifact container answers with status 200.

#### Scenario: Ready
- **WHEN** `GET /ready` answers with status 200
- **THEN** the module creates the initial repositories and then gives the container

#### Scenario: Server exits during start
- **WHEN** the OpenArtifact container exits before `GET /ready` succeeds
- **THEN** the start fails with a not-ready error that holds the exit code and the last log lines, and the module removes both containers and the network

### Requirement: OpenArtifact admin credentials
The OpenArtifact module SHALL create the admin user `admin` with the password of the request, SHALL use a fixed default password when the caller sets none, and SHALL reject a password of fewer than 12 characters with a typed error.

#### Scenario: Admin login
- **WHEN** a caller sets the admin password `correct-horse-battery`
- **THEN** a login as `admin` with that password succeeds when the container is ready

#### Scenario: Short password
- **WHEN** a caller sets the admin password `short-pass1` (11 characters)
- **THEN** the call fails with a password error

### Requirement: OpenArtifact secrets
The OpenArtifact module SHALL give each container a new random encryption key and a new random login-state key, so that no two containers share secrets and the caller does not have to set them.

#### Scenario: Two containers
- **WHEN** a caller starts two OpenArtifact containers
- **THEN** their encryption keys differ

### Requirement: OpenArtifact initial repositories
WHEN a caller adds initial repositories, each with a name and a format, the OpenArtifact module SHALL create each one as a hosted repository after the server is ready and before it gives the container. The module SHALL accept a name only when it has 1 to 100 letters, digits, hyphens or underscores and starts with a letter or a digit, and SHALL reject other names with a typed error.

#### Scenario: Repositories exist
- **WHEN** a caller adds the repositories `libs` with the format Maven and `web` with the format npm
- **THEN** the repository list of the server holds `libs` with the format `maven` and `web` with the format `npm`

#### Scenario: Invalid repository name
- **WHEN** a caller adds the repository name `Bad Name`
- **THEN** the call fails with a repository name error that names `Bad Name`

#### Scenario: Repository creation fails
- **WHEN** the server refuses to create a repository
- **THEN** the start fails with an error that names the repository and the answer of the server, and the module removes both containers and the network

### Requirement: OpenArtifact connection details
WHEN an OpenArtifact container runs, the module SHALL give the base URL `http://<host>:<mapped port>`, the admin user and password, an access token of the admin user, and for each initial repository the URL `<base URL>/repos/<name>/`.

#### Scenario: Base URL
- **WHEN** the mapped port of `8080/tcp` is 49600 on a local Unix socket endpoint
- **THEN** the base URL is `http://localhost:49600` and the URL of the repository `libs` is `http://localhost:49600/repos/libs/`

#### Scenario: Access token
- **WHEN** a client sends `GET /api/v1/repositories` with the header `Authorization: Bearer <access token>`
- **THEN** the server answers with status 200

### Requirement: OpenArtifact cleanup
The OpenArtifact module SHALL remove the OpenArtifact container, the PostgreSQL container and the network when the caller stops the container or the scope of the container ends, also when the scope ends with an error.

#### Scenario: Scope ends with an error
- **WHEN** the body of the scope raises an error
- **THEN** no container or network of the OpenArtifact request remains, and the error reaches the caller
