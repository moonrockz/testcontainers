///|
/// A running PostgreSQL container and its connection details.
pub struct PostgresContainer {
  container : @tc_runtime.Container
  connection : @postgres.PostgresConnection
}

///|
/// The running container, for exec, logs and file copy.
pub fn PostgresContainer::container(
  self : PostgresContainer,
) -> @tc_runtime.Container {
  self.container
}

///|
/// The host, the mapped port, the database, the user and the password.
pub fn PostgresContainer::connection(
  self : PostgresContainer,
) -> @postgres.PostgresConnection {
  self.connection
}

///|
/// `postgres://<user>:<password>@<host>:<port>/<database>`.
pub fn PostgresContainer::connection_url(self : PostgresContainer) -> String {
  self.connection.url()
}

///|
/// Starts a PostgreSQL container in `session`. Stop it with `container().stop()`, or let the session
/// remove it.
pub async fn run(
  session : @tc_runtime.Session,
  request : @postgres.PostgresRequest,
) -> PostgresContainer {
  let container = @tc_runtime.Container::start(
    session,
    request.to_container_request(),
  )
  let connection = @postgres.PostgresConnection::{
    host: container.host(),
    port: container.mapped_port(@tc.ExposedPort(@postgres.postgres_port)),
    database: request.database().to_string(),
    user: request.user().to_string(),
    password: request.password().to_string(),
  }
  { container, connection, }
}

///|
/// Starts a PostgreSQL container, runs `body` with it, and removes it when `body` returns, raises an error
/// or is cancelled.
pub async fn[X] with_postgres(
  session : @tc_runtime.Session,
  request : @postgres.PostgresRequest,
  body : async (PostgresContainer) -> X,
) -> X {
  let postgres = run(session, request)
  defer @async.protect_from_cancel(() => {
    postgres.container.stop() catch {
      _ => ()
    }
  })
  body(postgres)
}
