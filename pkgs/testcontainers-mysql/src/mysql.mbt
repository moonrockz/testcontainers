///|
/// The image that the module starts by default. The README names the same tag.
pub let default_image : String = "mysql:8.4.13"

///|
/// The MySQL port in the container.
pub let mysql_port : Int32 = 3306

///|
/// The folder where the image runs init scripts at the first start.
pub let init_folder : String = "/docker-entrypoint-initdb.d"

///|
/// Raised when a MySQL setting is not valid.
#derive(Eq, Debug)
pub(all) suberror MysqlSettingError {
  EmptyDatabase
  EmptyUser
  EmptyPassword
}

///|
/// A request for a MySQL container. The defaults give the database `test`, the user `test` and the
/// password `test`; the root password is the same password.
#derive(Eq, Debug)
struct MysqlRequest {
  image : @tc.ImageReference
  database : String
  user : String
  password : String
  init_scripts : Array[String]
}

///|
/// The default MySQL request.
pub fn MysqlRequest::MysqlRequest() -> MysqlRequest {
  {
    image: @tc.ImageReference(default_image) catch {
      _ => panic()
    },
    database: "test",
    user: "test",
    password: "test",
    init_scripts: [],
  }
}

///|
pub fn MysqlRequest::with_image(
  self : MysqlRequest,
  image : @tc.ImageReference,
) -> MysqlRequest {
  { ..self, image, }
}

///|
pub fn MysqlRequest::with_database(
  self : MysqlRequest,
  database : String,
) -> MysqlRequest raise MysqlSettingError {
  if database.is_empty() {
    raise EmptyDatabase
  }
  { ..self, database, }
}

///|
/// Sets the user. For `root`, the module sets only the root password.
pub fn MysqlRequest::with_user(
  self : MysqlRequest,
  user : String,
) -> MysqlRequest raise MysqlSettingError {
  if user.is_empty() {
    raise EmptyUser
  }
  { ..self, user, }
}

///|
pub fn MysqlRequest::with_password(
  self : MysqlRequest,
  password : String,
) -> MysqlRequest raise MysqlSettingError {
  if password.is_empty() {
    raise EmptyPassword
  }
  { ..self, password, }
}

///|
/// Adds an SQL script that the server runs in the database at the first start, after the scripts added
/// before it.
pub fn MysqlRequest::with_init_script(
  self : MysqlRequest,
  sql : String,
) -> MysqlRequest {
  let scripts = self.init_scripts.copy()
  scripts.push(sql)
  { ..self, init_scripts: scripts, }
}

///|
pub fn MysqlRequest::image(self : MysqlRequest) -> @tc.ImageReference {
  self.image
}

///|
pub fn MysqlRequest::database(self : MysqlRequest) -> String {
  self.database
}

///|
pub fn MysqlRequest::user(self : MysqlRequest) -> String {
  self.user
}

///|
pub fn MysqlRequest::password(self : MysqlRequest) -> String {
  self.password
}

///|
pub fn MysqlRequest::init_scripts(self : MysqlRequest) -> ArrayView[String] {
  self.init_scripts
}

///|
/// The file name of the init script at `index`: the image runs the files in name order.
pub fn init_script_name(index : Int32) -> String {
  let number = (index + 1).to_string()
  "\{"0".repeat(3 - number.length())}\{number}-init.sql"
}

///|
/// The environment of the image. For the user `root`, only the root password; else the database, the user,
/// its password, and the same password for root.
pub fn MysqlRequest::environment(
  self : MysqlRequest,
) -> Array[(String, String)] {
  if self.user == "root" {
    [("MYSQL_DATABASE", self.database), ("MYSQL_ROOT_PASSWORD", self.password)]
  } else {
    [
      ("MYSQL_DATABASE", self.database),
      ("MYSQL_USER", self.user),
      ("MYSQL_PASSWORD", self.password),
      ("MYSQL_ROOT_PASSWORD", self.password),
    ]
  }
}

///|
/// The container request. The server is ready when the configured user runs `SELECT 1` over TCP inside
/// the container, which happens only on the final server after the init scripts, and the port is open.
pub fn MysqlRequest::to_container_request(
  self : MysqlRequest,
) -> @tc.ContainerRequest raise {
  let port = @tc.ExposedPort(mysql_port)
  let mut request = @tc.ContainerRequest(self.image).with_exposed_port(port)
  for entry in self.environment() {
    request = request.with_env_text(entry.0, entry.1)
  }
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
          "mysql",
          "-h",
          "127.0.0.1",
          "-u",
          self.user,
          "-p\{self.password}",
          "-e",
          "SELECT 1",
        ]),
      ),
      @tc.WaitStrategy::listening_port(port),
    ]),
  )
}

///|
/// What a test needs to connect to a running MySQL server.
#derive(Eq, Debug)
pub(all) struct MysqlConnection {
  host : String
  port : Int32
  database : String
  user : String
  password : String
}

///|
/// `mysql://<user>:<password>@<host>:<port>/<database>`, with each part percent-encoded.
pub fn MysqlConnection::url(self : MysqlConnection) -> String {
  let user = @tc.percent_encode(self.user)
  let password = @tc.percent_encode(self.password)
  let database = @tc.percent_encode(self.database)
  "mysql://\{user}:\{password}@\{self.host}:\{self.port}/\{database}"
}
