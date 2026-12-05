///|
/// A running Artifactory server with its database, and where it is.
pub struct ArtifactoryContainer {
  group : @tc_runtime.ContainerGroup
  server : @tc_runtime.Container
  database : @tc_runtime.Container
  connection : @artifactory.ArtifactoryConnection
}

///|
/// The server container.
pub fn ArtifactoryContainer::container(
  self : ArtifactoryContainer,
) -> @tc_runtime.Container {
  self.server
}

///|
/// The PostgreSQL container of the server.
pub fn ArtifactoryContainer::database(
  self : ArtifactoryContainer,
) -> @tc_runtime.Container {
  self.database
}

///|
/// The URLs, the edition and the admin credentials.
pub fn ArtifactoryContainer::connection(
  self : ArtifactoryContainer,
) -> @artifactory.ArtifactoryConnection {
  self.connection
}

///|
/// `http://<host>:<mapped port>`.
pub fn ArtifactoryContainer::base_url(self : ArtifactoryContainer) -> String {
  self.connection.base_url()
}

///|
/// Removes the server, then the database, then the network. A second call does nothing.
pub async fn ArtifactoryContainer::stop(self : ArtifactoryContainer) -> Unit {
  self.group.stop()
}

///|
/// Raised when the random source of the operating system gives no bytes for the server keys.
#derive(Debug)
pub(all) suberror KeyError {
  NoRandomKeys
}

///|
/// Starts an Artifactory server (`ArtifactoryOssRequest` or `ArtifactoryJcrRequest`) and its PostgreSQL
/// database on a new network in `session`. A JCR request must accept the JFrog EULA: else `run` raises
/// `EulaNotAccepted` before it starts any container. When a step fails, it removes what it started and
/// raises the error of the step.
pub async fn[R : @artifactory.ArtifactoryRequest] run(
  session : @tc_runtime.Session,
  request : R,
) -> ArtifactoryContainer {
  request.check_startable()
  guard @env.rand(@artifactory.key_bytes) is Some(keys) else {
    raise NoRandomKeys
  }
  let group = @tc_runtime.ContainerGroup::create(session)
  errdefer @async.protect_from_cancel(() => group.stop() catch { _ => () })
  let network = group.network().name()
  let database = group.start(@artifactory.database_request(network))
  let server = group.start(@artifactory.server_request(request, network, keys))
  let host = server.host()
  let port = server.mapped_port(@tc.ExposedPort(@artifactory.http_port))
  let edition = request.edition()
  if edition is Jcr {
    let accepted = @tc_runtime.http_request(
      host,
      port,
      Post,
      @artifactory.eula_accept_route,
      headers=@artifactory.eula_accept_headers(),
    )
    @artifactory.check_eula_accepted(accepted.status(), accepted.text())
  }
  let connection = @artifactory.ArtifactoryConnection::{
    host,
    port,
    edition,
    admin_user: @artifactory.admin_user,
    admin_password: @artifactory.admin_password,
  }
  { group, server, database, connection, }
}

///|
/// Starts an Artifactory server with its database, runs `body` with it, and removes the server, the
/// database and the network when `body` returns, raises an error or is cancelled.
pub async fn[R : @artifactory.ArtifactoryRequest, X] with_artifactory(
  session : @tc_runtime.Session,
  request : R,
  body : async (ArtifactoryContainer) -> X,
) -> X {
  let artifactory = run(session, request)
  defer @async.protect_from_cancel(() => artifactory.stop() catch { _ => () })
  body(artifactory)
}
