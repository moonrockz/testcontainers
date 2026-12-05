///|
/// A running S3 container and its connection details.
pub struct S3Container {
  container : @tc_runtime.Container
  connection : @s3.S3Connection
}

///|
/// The running container, for exec, logs and file copy.
pub fn S3Container::container(self : S3Container) -> @tc_runtime.Container {
  self.container
}

///|
/// The endpoint, the region, the credentials and the path-style rule.
pub fn S3Container::connection(self : S3Container) -> @s3.S3Connection {
  self.connection
}

///|
/// `http://<host>:<mapped port>`.
pub fn S3Container::endpoint_url(self : S3Container) -> String {
  self.connection.endpoint_url()
}

///|
/// Starts an S3 container for `request` (`S3MockRequest` or `RustFsRequest`) in `session`.
pub async fn[R : @s3.S3Request] run(
  session : @tc_runtime.Session,
  request : R,
) -> S3Container {
  let container = @tc_runtime.Container::start(
    session,
    request.container_request(),
  )
  let connection = @s3.S3Connection::{
    host: container.host(),
    port: container.mapped_port(@tc.ExposedPort(request.s3_port())),
    region: @s3.region,
    access_key: request.access_key(),
    secret_key: request.secret_key(),
    path_style: true,
  }
  { container, connection, }
}

///|
/// Starts an S3 container, runs `body` with it, and removes it when `body` returns, raises an error or is
/// cancelled.
pub async fn[R : @s3.S3Request, X] with_s3(
  session : @tc_runtime.Session,
  request : R,
  body : async (S3Container) -> X,
) -> X {
  let s3 = run(session, request)
  defer @async.protect_from_cancel(() => s3.container.stop() catch { _ => () })
  body(s3)
}
