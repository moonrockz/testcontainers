///|
/// A running Spark Connect server and where it is.
pub struct SparkContainer {
  container : @tc_runtime.Container
  connection : @spark.SparkConnection
}

///|
/// The running container, for exec, logs and file copy.
pub fn SparkContainer::container(
  self : SparkContainer,
) -> @tc_runtime.Container {
  self.container
}

///|
/// The host and the mapped ports of `15002/tcp` and `4040/tcp`.
pub fn SparkContainer::connection(
  self : SparkContainer,
) -> @spark.SparkConnection {
  self.connection
}

///|
/// `sc://<host>:<mapped port of 15002>`.
pub fn SparkContainer::connect_url(self : SparkContainer) -> String {
  self.connection.connect_url()
}

///|
/// `http://<host>:<mapped port of 4040>`.
pub fn SparkContainer::ui_url(self : SparkContainer) -> String {
  self.connection.ui_url()
}

///|
/// Starts a Spark Connect server in `session`. Stop it with `container().stop()`, or let the session remove it.
pub async fn run(
  session : @tc_runtime.Session,
  request : @spark.SparkRequest,
) -> SparkContainer {
  let container = @tc_runtime.Container::start(
    session,
    request.to_container_request(),
  )
  let connection = @spark.SparkConnection::{
    host: container.host(),
    connect_port: container.mapped_port(@tc.ExposedPort(@spark.connect_port)),
    ui_port: container.mapped_port(@tc.ExposedPort(@spark.ui_port)),
  }
  { container, connection, }
}

///|
/// Starts a Spark Connect server, runs `body` with it, and removes it when `body` returns, raises an error or
/// is cancelled.
pub async fn[X] with_spark(
  session : @tc_runtime.Session,
  request : @spark.SparkRequest,
  body : async (SparkContainer) -> X,
) -> X {
  let spark = run(session, request)
  defer @async.protect_from_cancel(() => {
    spark.container.stop() catch {
      _ => ()
    }
  })
  body(spark)
}
