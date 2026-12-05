# moonrockz/testcontainers-openartifact

[OpenArtifact](https://github.com/openartifact/openartifact) module for Testcontainers for MoonBit. It
starts an OpenArtifact server with its own PostgreSQL database, creates the hosted repositories of the
test, and gives the base URL, the admin credentials and an access token.

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers-openartifact` | `OpenArtifactRequest`, `RepositoryName`, `RepositoryFormat`, `OpenArtifactConnection` | all four |
| `moonrockz/testcontainers-openartifact/runtime` | `run`, `with_openartifact`, `OpenArtifactContainer` | native |

## Defaults

| Setting | Default |
| --- | --- |
| Server image | `ghcr.io/openartifact/openartifact:0.26.0` |
| Database image | `postgres:18.7-alpine`, from the PostgreSQL module |
| Port | `8080/tcp` |
| Admin user | `admin` |
| Admin password | `openartifact-test-admin` |

The module starts the database and the server on a new network; the server reaches the database as
`openartifact-db`. Each server gets new random encryption and login-state keys. The server is ready when
`GET /ready` answers 200. Then the module logs in as `admin`, creates each initial repository as a hosted
repository and creates an access token. `stop`, or the end of `with_openartifact`, removes the server, the
database and the network.

The admin password is a test value for throwaway containers. `with_admin_password` sets another one, as an
`AdminPassword`; `AdminPassword` raises `AdminPasswordTooShort` for fewer than 12 characters, as the server
requires. The server refuses basic authentication with
the password on its API, so use the access token: `Authorization: Bearer <token>`.

A repository name has 1 to 100 letters, digits, hyphens or underscores and starts with a letter or a digit.
OpenArtifact is under the AGPL; the module only pulls and runs its published image.

## Use

```mbt check
///|
test "a server with two repositories" {
  let request = @openartifact.OpenArtifactRequest()
    .with_admin_password(@openartifact.AdminPassword("correct-horse-battery"))
    .with_repository(@openartifact.RepositoryName("libs"), Maven)
    .with_repository(@openartifact.RepositoryName("web"), Npm)
  inspect(request.repositories().length(), content="2")
  let libs = @openartifact.RepositoryName("libs")
  let connection = @openartifact.OpenArtifactConnection(
    "localhost",
    49600,
    request.admin_password(),
    "oa_example",
    [libs, @openartifact.RepositoryName("web")],
  )
  inspect(
    connection.repository_url(libs),
    content="http://localhost:49600/repos/libs/",
  )
}
```

On native, `with_openartifact` starts the server and removes it when the body ends:

```moonbit nocheck
///|
async test "publish a package" {
  @runtime.with_session(session => {
    let request = @openartifact.OpenArtifactRequest().with_repository(
      @openartifact.RepositoryName("libs"),
      Maven,
    )
    @openartifact_runtime.with_openartifact(session, request, oa => {
      let url = oa.repository_url(@openartifact.RepositoryName("libs")) // http://localhost:49600/repos/libs/
      let token = oa.connection().access_token()
      ...
    })
  })
}
```
