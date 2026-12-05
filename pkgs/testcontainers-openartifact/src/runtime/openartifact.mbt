///|
/// A running OpenArtifact server with its database, and what a test needs to use it.
pub struct OpenArtifactContainer {
  group : @tc_runtime.ContainerGroup
  server : @tc_runtime.Container
  database : @tc_runtime.Container
  connection : @openartifact.OpenArtifactConnection
}

///|
/// The server container.
pub fn OpenArtifactContainer::container(
  self : OpenArtifactContainer,
) -> @tc_runtime.Container {
  self.server
}

///|
/// The PostgreSQL container of the server.
pub fn OpenArtifactContainer::database(
  self : OpenArtifactContainer,
) -> @tc_runtime.Container {
  self.database
}

///|
/// The base URL, the admin credentials, the access token and the initial repositories.
pub fn OpenArtifactContainer::connection(
  self : OpenArtifactContainer,
) -> @openartifact.OpenArtifactConnection {
  self.connection
}

///|
/// `http://<host>:<mapped port>`.
pub fn OpenArtifactContainer::base_url(self : OpenArtifactContainer) -> String {
  self.connection.base_url()
}

///|
/// `<base URL>/repos/<name>/`.
pub fn OpenArtifactContainer::repository_url(
  self : OpenArtifactContainer,
  name : String,
) -> String {
  self.connection.repository_url(name)
}

///|
/// Removes the server, then the database, then the network. A second call does nothing.
pub async fn OpenArtifactContainer::stop(self : OpenArtifactContainer) -> Unit {
  self.group.stop()
}

///|
/// Logs in as admin, creates the initial repositories and the access token. Gives the token.
async fn set_up(
  host : String,
  port : Int32,
  request : @openartifact.OpenArtifactRequest,
) -> String {
  let login = @tc_runtime.http_request(
    host,
    port,
    Post,
    "/api/v1/auth/login",
    body=@openartifact.login_body(request.admin_password()),
    content_type="application/json",
  )
  guard login.status() == 200 &&
    @openartifact.login_session(login.headers()) is Some(session) else {
    raise @openartifact.LoginFailed(
      status=login.status(),
      message=@openartifact.error_message(login.text()),
    )
  }
  for repository in request.repositories() {
    let created = @tc_runtime.http_request(
      host,
      port,
      Post,
      "/api/v1/repositories",
      body=@openartifact.repository_body(repository.0, repository.1),
      content_type="application/json",
      headers=session.headers(),
    )
    @openartifact.check_repository_created(
      repository.0,
      created.status(),
      created.text(),
    )
  }
  let token = @tc_runtime.http_request(
    host,
    port,
    Post,
    "/api/v1/auth/tokens",
    body=@openartifact.token_body(),
    content_type="application/json",
    headers=session.headers(),
  )
  @openartifact.decode_token(token.status(), token.text())
}

///|
/// Raised when the random source of the operating system gives no bytes for the server keys.
#derive(Debug)
pub(all) suberror KeyError {
  NoRandomKeys
}

///|
/// Starts an OpenArtifact server and its PostgreSQL database on a new network in `session`, and creates
/// the initial repositories and an access token when the server is ready. When a step fails, it removes
/// what it started and raises the error of the step.
pub async fn run(
  session : @tc_runtime.Session,
  request : @openartifact.OpenArtifactRequest,
) -> OpenArtifactContainer {
  guard @env.rand(@openartifact.key_bytes) is Some(keys) else {
    raise NoRandomKeys
  }
  let group = @tc_runtime.ContainerGroup::create(session)
  errdefer @async.protect_from_cancel(() => group.stop() catch { _ => () })
  let network = group.network().name()
  let database = group.start(@openartifact.database_request(network))
  let server = group.start(request.to_container_request(network, keys))
  let host = server.host()
  let port = server.mapped_port(@tc.ExposedPort(@openartifact.http_port))
  let access_token = set_up(host, port, request)
  let connection = @openartifact.OpenArtifactConnection::{
    host,
    port,
    admin_user: @openartifact.admin_user,
    admin_password: request.admin_password(),
    access_token,
    repositories: request
    .repositories()
    .iter()
    .map(r => r.0.to_string())
    .collect(),
  }
  { group, server, database, connection, }
}

///|
/// Starts an OpenArtifact server with its database, runs `body` with it, and removes the server, the
/// database and the network when `body` returns, raises an error or is cancelled.
pub async fn[X] with_openartifact(
  session : @tc_runtime.Session,
  request : @openartifact.OpenArtifactRequest,
  body : async (OpenArtifactContainer) -> X,
) -> X {
  let openartifact = run(session, request)
  defer @async.protect_from_cancel(() => openartifact.stop() catch { _ => () })
  body(openartifact)
}
