# Design

## Context

See [proposal.md](proposal.md) for the motivation. This change builds on the core of
`add-core-and-first-modules`: requests, wait strategies, sessions, networks, `Container::start` with
`after_start`, and the PostgreSQL module.

Observed behavior of the pinned images, from probes on Docker Desktop (macOS, arm64):

| Image | Observed |
| --- | --- |
| `releases-docker.jfrog.io/jfrog/artifactory-oss:7.161.26` | About 5 GB. Refuses to start without PostgreSQL ("Cannot start the application with a database other than PostgreSQL"). Without `JF_SHARED_SECURITY_MASTERKEY` it fails on a missing `master.key`. With PostgreSQL and the keys, `GET /artifactory/api/system/ping` on port 8082 answers `OK` after 74 s. Uses 3.7 GiB of memory. `admin:password` works. The repository `example-repo-local` (Generic) exists; upload and download work. `PUT /artifactory/api/repositories/{key}` answers 400: "This REST API is available only in Artifactory Pro". |
| `releases-docker.jfrog.io/jfrog/artifactory-jcr:7.161.26` | The same platform, start (76 s) and default credentials; license "JFrog Container Registry". The REST API lists `example-repo-local`, but uploads and `GET /v2/` answer 503: "In order to use Artifactory you must accept the EULA first". |
| `ghcr.io/openartifact/openartifact:0.26.0` | Shell-less image, port 8080, user 10001. Needs PostgreSQL, `OPENARTIFACT_SECRET_KEY` and `AUTH_HMAC_KEY`. `GET /ready` answers 200 about 1 s after start. `OPENARTIFACT_BOOTSTRAP_ADMIN_PASSWORD` sets the admin password on an empty database and must have at least 12 characters, else the server exits with code 1. With a set password, `must_change_password` is false. Basic authentication with the password is refused on the management API; a session (`POST /api/v1/auth/login`, cookies `oa_session` and `oa_csrf`, header `X-CSRF-Token`) or a bearer token works. |

Neither testcontainers-java nor testcontainers-go has an Artifactory or OpenArtifact module. Users there
start a `GenericContainer` and a database by hand. The closest pattern is a module that starts more
than one container, such as the Go `compose` module.

## Goals / Non-Goals

**Goals:**

- One call starts a working repository server, with its database, for a test.
- The test gets everything that a client needs: URLs, credentials and, for OpenArtifact, a token and
  its repositories.
- No secret is fixed in code except a documented test password, and no two servers share keys.

**Non-Goals:**

- Repository creation on Artifactory (Pro only, see Context).
- Reuse of one server across test runs.

## Decisions

The worked example is a test that starts OpenArtifact with the repository `libs` (Maven):

```mbt
@openartifact_runtime.with_openartifact(
  session,
  @openartifact.OpenArtifactRequest().with_repository(@openartifact.RepositoryName("libs"), Maven),
  oa => {
    let url = oa.repository_url("libs") // http://localhost:49600/repos/libs/
    let token = oa.connection().access_token
    ...
  },
)
```

### PAIR-1. A server with its own database

Both products need PostgreSQL. Each module starts a group of three resources in its session:

```text
1. network  tc-<session>-<n>                 (core Network::create)
2. postgres alias "<module>-db" on network   (PostgreSQL module request + with_network)
3. server   on network, mapped port          (module request, env points at "<module>-db")
stop: server, then postgres, then network
```

The module builds the database request from `@postgres.PostgresRequest()` and adds the network with
`ContainerRequest::with_network`, so the PostgreSQL module does not change. The database name, user
and password are fixed test values, because only the server sees them.

When a step fails, the module removes the resources that it already made, in reverse order, and
raises the error of the failed step. The session also tracks each resource, so a crash leaves
nothing that Ryuk does not remove.

Alternative: the caller gives a running PostgreSQL. Rejected as the default, because it makes the
first use harder; it can come later as an option.

### PAIR-2. One group value

`ArtifactoryContainer` and `OpenArtifactContainer` hold the network, the database container and the
server container. `container()` gives the server container; `database()` gives the PostgreSQL
container. `stop()` removes the three in the order of PAIR-1 and is idempotent. `with_artifactory`
and `with_openartifact` call `stop` when the scope ends.

### ART-1. Artifactory backends

`ArtifactoryOssRequest` and `ArtifactoryJcrRequest` are two request types, as the S3 module has two.
Both implement the trait `ArtifactoryRequest` (container request and edition), so one `run` starts
either. The server container gets:

| Variable | Value |
| --- | --- |
| `JF_SHARED_DATABASE_TYPE`, `_DRIVER`, `_URL`, `_USERNAME`, `_PASSWORD` | PostgreSQL on `artifactory-db:5432` |
| `JF_SHARED_SECURITY_MASTERKEY`, `JF_SHARED_SECURITY_JOINKEY` | New random 32-byte hex values |

The module exposes `8082/tcp`, the router port that serves the UI, the REST API and the Docker
registry API of JCR. The container is ready when `GET /artifactory/api/system/ping` on 8082 answers
200, with a startup timeout of 5 minutes, because the probe took 74 s on a fast machine.

The admin credentials are the image defaults, `admin` and `password`. The image can take another
password from `/opt/jfrog/artifactory/var/etc/access/bootstrap.creds`, but the Access service refuses
the file unless its mode is 0600 and the `artifactory` user owns it. The probe with a root-owned file
failed: "Expected permissions are: OWNER_READ OWNER_WRITE". The core tar writer sets no file owner, so
a custom password needs a core change to container files. It is out of scope for this change.

`ArtifactoryConnection` gives the base URL `http://<host>:<port>`, the API URL
`<base URL>/artifactory/api`, the admin user and password, the edition, and for OSS the URL of
`example-repo-local`.

### ART-2. The JCR license agreement

JCR does not serve artifacts until someone accepts the JFrog EULA. The module does not accept it on
its own. `ArtifactoryJcrRequest::accept_eula()` records that the caller accepts the JFrog EULA, and
`run` raises `EulaNotAccepted` before it starts any container when the caller did not call it. With
the acceptance, the runtime accepts the EULA through the REST API after the server is ready and
before it gives the container. testcontainers-java uses the same model for licensed images, for
example `MSSQLServerContainer::acceptLicense()`.

The project owner accepted the JFrog EULA for throwaway test containers, for local runs and for the CI
`docker` job, on 2026-12-04. So the JCR acceptance test calls `accept_eula()` and runs in CI. The
accept call is `POST /artifactory/ui/jcr/eula/accept` with the admin credentials and the header
`X-Requested-With: XMLHttpRequest`; it answers 200. A probe on 2026-12-05 showed that after it, an
upload to `example-repo-local` answers 201 and `GET /v2/` answers 200, where both answered 503 before.
Any other status raises `EulaAcceptFailed(status, message)`. The OSS edition has no EULA step.

### OA-1. OpenArtifact start and secrets

The server container gets `DB_*` for `openartifact-db`, `STORAGE_BACKEND=filesystem` with
`STORAGE_PATH=/var/lib/openartifact/artifacts`, `OPENARTIFACT_BOOTSTRAP_ADMIN_PASSWORD`, and new
random 32-byte hex values for `OPENARTIFACT_SECRET_KEY` and `AUTH_HMAC_KEY`. The runtime takes the
random bytes from `@env.rand`, as the session identifier does; the pure package takes them as an
argument, so it stays pure and its tests are fixed. The default admin password is
`openartifact-test-admin` (23 characters).

The container is ready when `GET /ready` on 8080 answers 200 and the database container is ready.

### OA-2. Initial repositories and the access token

After the server is ready, the runtime does, in order:

1. `POST /api/v1/auth/login` with the admin password. The answer sets `oa_session` and `oa_csrf`.
2. For each initial repository: `POST /api/v1/repositories` with `{"name", "format"}`, the
   session cookie and `X-CSRF-Token`. Status 201 is success; any other status raises
   `RepositoryCreateFailed(name, status, message)`.
3. `POST /api/v1/auth/tokens` with `{"name": "testcontainers", "kind": "access"}`. The answer holds the
   token once, in `token`.

This needs two additive changes in the core:

- `HttpResponse::headers()`, which gives all headers in order, because a response has two
  `Set-Cookie` headers.
- An optional `headers` argument on `@runtime.http_request`, for `Cookie`, `X-CSRF-Token` and
  `Authorization`.

The cookie parsing, the request bodies and the answer decoding are pure functions of the
OpenArtifact package, tested on four targets.

`RepositoryFormat` is an enum of the formats that the API accepts for hosted repositories (`maven`,
`npm`, `pypi`, `docker`, `helm`, `raw`, and the others of the API list). An enum makes an unknown
format impossible to write.

### TEST-1. Tests and CI cost

`tests/openartifact-acceptance/` covers each scenario of `modules/openartifact`; the server starts in
seconds. The server refuses only a duplicate repository name, which a request
cannot hold, so no real server refuses a repository of a valid request. The scenario "Repository
creation fails" is therefore verified in two parts: a unit test of the answer check (status 409 gives
`RepositoryCreateFailed` with the name and the message), and the scenario "Server exits during start",
which shows that a failed step after the group starts removes both containers and the network. `tests/artifactory-acceptance/` starts one OSS and one JCR server and checks every scenario
on them in one test each, because each server costs minutes and gigabytes. The Docker CI job keeps
its 45-minute limit; the two Artifactory starts add about 5 minutes there.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The Artifactory images are about 5 GB and use 3.7 GiB of memory. Two at once can exhaust a CI runner. | The Artifactory tests run one server at a time. The README states the size and memory. |
| JFrog changes the start requirements in a 7.x patch (it removed embedded Derby). | The module pins the tag, and the acceptance test fails on a tag update that breaks the start. |
| OpenArtifact is young (0.x) and its API can change. | The module pins the tag and uses only the login, repository and token routes. |
| The default passwords are known values. | They are test-only values in throwaway containers; the README says so, and a caller can set others. |
| OpenArtifact and Artifactory licenses (AGPL, JFrog terms). | The modules only pull and run the published images; the repository does not distribute them. |

## Migration Plan

None. Two new modules; no existing API changes except the two additive core functions of OA-2.
