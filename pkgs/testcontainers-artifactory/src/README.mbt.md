# moonrockz/testcontainers-artifactory

JFrog Artifactory module for Testcontainers for MoonBit. It starts an Artifactory server, in the OSS or the
JFrog Container Registry (JCR) edition, with the PostgreSQL database that Artifactory 7 needs, and gives its
URLs and admin credentials.

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers-artifactory` | `ArtifactoryOssRequest`, `ArtifactoryJcrRequest`, `ArtifactoryConnection`, `Edition` | all four |
| `moonrockz/testcontainers-artifactory/runtime` | `run`, `with_artifactory`, `ArtifactoryContainer` | native |

## Editions

| Edition | Request | Image | Use it for |
| --- | --- | --- | --- |
| OSS | `ArtifactoryOssRequest` | `releases-docker.jfrog.io/jfrog/artifactory-oss:7.161.26` | Maven, Gradle, Ivy, SBT and generic repositories |
| JCR | `ArtifactoryJcrRequest` | `releases-docker.jfrog.io/jfrog/artifactory-jcr:7.161.26` | Docker and Helm registries |

Each image is about 5 GB, a server uses about 3.7 GiB of memory, and it takes more than a minute to
start. The module waits up to 5 minutes; `with_startup_timeout` changes that. Start one server at a time
on a small machine.

The module starts the database (`postgres:18.7-alpine`, from the PostgreSQL module) and the server on a new
network, and gives each server new random master and join keys. The server listens on `8082/tcp` and is
ready when `GET /artifactory/api/system/ping` answers 200. `stop`, or the end of `with_artifactory`, removes
the server, the database and the network.

## The JFrog EULA

JCR serves nothing until someone accepts the JFrog EULA. The module does not accept it for you: call
`accept_eula()` on the request to state that you accept it. Without it, `run` raises `EulaNotAccepted`
before it starts any container. With it, the module accepts the EULA on the server when the server is
ready. The OSS edition has no EULA step.

## Connection

| Value | Example |
| --- | --- |
| `base_url()` | `http://localhost:49700` |
| `api_url()` | `http://localhost:49700/artifactory/api` |
| `repository_url()` | `http://localhost:49700/artifactory/example-repo-local/` |
| Admin user and password | `admin`, `password` |

The admin credentials are the defaults of the image; the module cannot change them yet. The free editions
cannot create repositories through the REST API, so use `example-repo-local`, which the image creates.

## Use

```mbt check
///|
test "an OSS and a JCR request" {
  let oss = @artifactory.ArtifactoryOssRequest()
  inspect(
    @artifactory.ArtifactoryRequest::edition(oss).license(),
    content="Artifactory OSS",
  )
  let jcr = @artifactory.ArtifactoryJcrRequest().accept_eula()
  inspect(jcr.eula_accepted(), content="true")
  let connection : @artifactory.ArtifactoryConnection = {
    host: "localhost",
    port: 49700,
    edition: Oss,
    admin_user: @artifactory.admin_user,
    admin_password: @artifactory.admin_password,
  }
  inspect(
    connection.api_url(),
    content="http://localhost:49700/artifactory/api",
  )
}
```

On native, `with_artifactory` starts the server and removes it when the body ends:

```moonbit nocheck
///|
async test "deploy an artifact" {
  @runtime.with_session(session => {
    @artifactory_runtime.with_artifactory(
      session,
      @artifactory.ArtifactoryOssRequest(),
      af => {
        let repository = af.connection().repository_url()
        ...
      },
    )
  })
}
```
