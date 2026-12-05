///|
/// A running NGINX container and where it is.
pub struct NginxContainer {
  container : @tc_runtime.Container
  connection : @nginx.NginxConnection
}

///|
/// The running container, for exec, logs and file copy.
pub fn NginxContainer::container(
  self : NginxContainer,
) -> @tc_runtime.Container {
  self.container
}

///|
/// The host and the mapped port of `80/tcp`.
pub fn NginxContainer::connection(
  self : NginxContainer,
) -> @nginx.NginxConnection {
  self.connection
}

///|
/// `http://<host>:<mapped port>`.
pub fn NginxContainer::base_url(self : NginxContainer) -> String {
  self.connection.base_url()
}

///|
/// Starts an NGINX container in `session`. Stop it with `container().stop()`, or let the session remove it.
pub async fn run(
  session : @tc_runtime.Session,
  request : @nginx.NginxRequest,
) -> NginxContainer {
  let container = @tc_runtime.Container::start(
    session,
    request.to_container_request(),
  )
  let connection = @nginx.NginxConnection::{
    host: container.host(),
    port: container.mapped_port(@tc.ExposedPort(@nginx.http_port)),
  }
  { container, connection, }
}

///|
/// Starts an NGINX container, runs `body` with it, and removes it when `body` returns, raises an error or
/// is cancelled.
pub async fn[X] with_nginx(
  session : @tc_runtime.Session,
  request : @nginx.NginxRequest,
  body : async (NginxContainer) -> X,
) -> X {
  let nginx = run(session, request)
  defer @async.protect_from_cancel(() => {
    nginx.container.stop() catch {
      _ => ()
    }
  })
  body(nginx)
}
