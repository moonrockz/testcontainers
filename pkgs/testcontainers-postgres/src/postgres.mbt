///|
/// The image that the module starts by default. The README names the same tag.
pub let default_image : String = "postgres:18.7-alpine"

///|
/// The PostgreSQL port in the container.
pub let postgres_port : Int32 = 5432

///|
/// The folder where the image runs init scripts at the first start.
pub let init_folder : String = "/docker-entrypoint-initdb.d"

///|
/// Raised when a PostgreSQL setting is not valid.
#derive(Eq, Debug)
pub(all) suberror PostgresSettingError {
  EmptyDatabase
  EmptyUser
  EmptyPassword
}

///|
/// A request for a PostgreSQL container. The defaults give the database `test`, the user `test` and the
/// password `test`.
#derive(Eq, Debug)
struct PostgresRequest {
  image : @tc.ImageReference
  database : String
  user : String
  password : String
  init_scripts : Array[String]
  base : @tc.ContainerRequest?
}

///|
/// The default PostgreSQL request.
pub fn PostgresRequest::PostgresRequest() -> PostgresRequest {
  {
    image: @tc.ImageReference(default_image) catch {
      _ => panic()
    },
    database: "test",
    user: "test",
    password: "test",
    init_scripts: [],
    base: None,
  }
}

///|
/// Uses another image, such as a PostgreSQL image with extensions.
pub fn PostgresRequest::with_image(
  self : PostgresRequest,
  image : @tc.ImageReference,
) -> PostgresRequest {
  { ..self, image, }
}

///|
pub fn PostgresRequest::with_database(
  self : PostgresRequest,
  database : String,
) -> PostgresRequest raise PostgresSettingError {
  if database.is_empty() {
    raise EmptyDatabase
  }
  { ..self, database, }
}

///|
pub fn PostgresRequest::with_user(
  self : PostgresRequest,
  user : String,
) -> PostgresRequest raise PostgresSettingError {
  if user.is_empty() {
    raise EmptyUser
  }
  { ..self, user, }
}

///|
pub fn PostgresRequest::with_password(
  self : PostgresRequest,
  password : String,
) -> PostgresRequest raise PostgresSettingError {
  if password.is_empty() {
    raise EmptyPassword
  }
  { ..self, password, }
}

///|
/// Adds an SQL script that the server runs at the first start, after the scripts added before it.
pub fn PostgresRequest::with_init_script(
  self : PostgresRequest,
  sql : String,
) -> PostgresRequest {
  let scripts = self.init_scripts.copy()
  scripts.push(sql)
  { ..self, init_scripts: scripts, }
}

///|
pub fn PostgresRequest::image(self : PostgresRequest) -> @tc.ImageReference {
  self.image
}

///|
pub fn PostgresRequest::database(self : PostgresRequest) -> String {
  self.database
}

///|
pub fn PostgresRequest::user(self : PostgresRequest) -> String {
  self.user
}

///|
pub fn PostgresRequest::password(self : PostgresRequest) -> String {
  self.password
}

///|
pub fn PostgresRequest::init_scripts(
  self : PostgresRequest,
) -> ArrayView[String] {
  self.init_scripts
}

///|
/// The file name of the init script at `index`: the image runs the files in name order.
pub fn init_script_name(index : Int32) -> String {
  let number = (index + 1).to_string()
  "\{"0".repeat(3 - number.length())}\{number}-init.sql"
}

///|
/// The container request: the image, the environment of the image, the exposed port, the init scripts
/// and the wait strategy. The server is ready when `pg_isready` succeeds over TCP inside the container,
/// which happens only after the init scripts, and the port is open.
pub fn PostgresRequest::to_container_request(
  self : PostgresRequest,
) -> @tc.ContainerRequest raise {
  let port = @tc.ExposedPort(postgres_port)
  let mut request = @tc.ContainerRequest(self.image)
    .with_exposed_port(port)
    .with_env_text("POSTGRES_DB", self.database)
    .with_env_text("POSTGRES_USER", self.user)
    .with_env_text("POSTGRES_PASSWORD", self.password)
  for i, sql in self.init_scripts {
    request = request.with_file(
      @tc.ContainerFile(
        @tc.ContainerPath("\{init_folder}/\{init_script_name(i)}"),
        @utf8.encode(sql),
      ),
    )
  }
  request.with_wait(
    @tc.WaitStrategy::all_of([
      @tc.WaitStrategy::command(
        @tc.CommandLine([
          "pg_isready",
          "-h",
          "127.0.0.1",
          "-U",
          self.user,
          "-d",
          self.database,
        ]),
      ),
      @tc.WaitStrategy::listening_port(port),
    ]),
  )
}

///|
/// What a test needs to connect to a running PostgreSQL server.
#derive(Eq, Debug)
pub(all) struct PostgresConnection {
  host : String
  port : Int32
  database : String
  user : String
  password : String
}

///|
/// `postgres://<user>:<password>@<host>:<port>/<database>`, with each part percent-encoded.
pub fn PostgresConnection::url(self : PostgresConnection) -> String {
  let user = @tc.percent_encode(self.user)
  let password = @tc.percent_encode(self.password)
  let database = @tc.percent_encode(self.database)
  "postgres://\{user}:\{password}@\{self.host}:\{self.port}/\{database}"
}
