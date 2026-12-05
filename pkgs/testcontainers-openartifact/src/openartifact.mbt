///|
/// The image that the module starts by default. The README names the same tag.
pub let default_image : String = "ghcr.io/openartifact/openartifact:0.26.0"

///|
/// The HTTP port of the server.
pub let http_port : Int32 = 8080

///|
/// The network alias of the database container.
pub let database_alias : String = "openartifact-db"

///|
/// The database name, user and password. Only the server sees them.
pub let database_name : String = "openartifact"

///|
/// The admin user that the server creates at first start.
pub let admin_user : String = "admin"

///|
/// The admin password when the caller sets none. It is a test value for throwaway containers.
pub let default_admin_password : String = "openartifact-test-admin"

///|
/// The shortest admin password that the server accepts.
pub let min_admin_password_length : Int32 = 12

///|
/// The number of random bytes that `to_container_request` needs: 32 for each of the two keys.
pub let key_bytes : Int32 = 64

///|
/// The name of the access token that the runtime creates.
pub let token_name : String = "testcontainers"

///|
/// Raised when a setting of the request is not valid.
#derive(Eq, Debug)
pub(all) suberror OpenArtifactSettingError {
  /// The admin password has fewer than 12 characters.
  AdminPasswordTooShort(Int32)
  /// A repository name breaks the naming rule of the server.
  InvalidRepositoryName(String)
  /// `to_container_request` got another number of random bytes than `key_bytes`.
  WrongKeyBytes(Int32)
  /// The port of a connection is not 1 to 65535.
  InvalidPort(Int32)
}

///|
/// The password of the user `admin`: at least 12 characters, as the server requires.
#derive(Eq, Debug)
struct AdminPassword {
  text : String
}

///|
/// Raises `AdminPasswordTooShort` for a password of fewer than 12 characters.
pub fn AdminPassword::AdminPassword(
  text : String,
) -> AdminPassword raise OpenArtifactSettingError {
  if text.length() < min_admin_password_length {
    raise AdminPasswordTooShort(text.length())
  }
  { text, }
}

///|
pub fn AdminPassword::to_string(self : AdminPassword) -> String {
  self.text
}

///|
/// A repository name: 1 to 100 letters, digits, hyphens or underscores, that starts with a letter or a
/// digit.
#derive(Eq, Debug)
struct RepositoryName {
  name : String
}

///|
fn is_letter_or_digit(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
}

///|
pub fn RepositoryName::RepositoryName(
  name : String,
) -> RepositoryName raise OpenArtifactSettingError {
  guard name.length() >= 1 && name.length() <= 100 else {
    raise InvalidRepositoryName(name)
  }
  guard name.get_char(0) is Some(first) && is_letter_or_digit(first) else {
    raise InvalidRepositoryName(name)
  }
  for c in name {
    if !(is_letter_or_digit(c) || c == '-' || c == '_') {
      raise InvalidRepositoryName(name)
    }
  }
  { name, }
}

///|
pub fn RepositoryName::to_string(self : RepositoryName) -> String {
  self.name
}

///|
pub impl Show for RepositoryName with fn output(self, logger) {
  logger.write_string(self.name)
}

///|
/// The formats of a hosted repository that the server API accepts.
#derive(Eq, Debug)
pub(all) enum RepositoryFormat {
  Ansible
  Apk
  Cargo
  Composer
  Conan
  Conda
  Deb
  Docker
  Go
  Helm
  Ivy
  Maven
  Nix
  Npm
  Nuget
  Pacman
  Pypi
  Raw
  Rpm
  Rubygems
  Sbt
  Terraform
}

///|
/// The value of the format in the server API, such as `maven`.
pub fn RepositoryFormat::to_string(self : RepositoryFormat) -> String {
  match self {
    Ansible => "ansible"
    Apk => "apk"
    Cargo => "cargo"
    Composer => "composer"
    Conan => "conan"
    Conda => "conda"
    Deb => "deb"
    Docker => "docker"
    Go => "go"
    Helm => "helm"
    Ivy => "ivy"
    Maven => "maven"
    Nix => "nix"
    Npm => "npm"
    Nuget => "nuget"
    Pacman => "pacman"
    Pypi => "pypi"
    Raw => "raw"
    Rpm => "rpm"
    Rubygems => "rubygems"
    Sbt => "sbt"
    Terraform => "terraform"
  }
}

///|
pub impl Show for RepositoryFormat with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// A request for an OpenArtifact server with its own PostgreSQL database.
#derive(Eq, Debug)
struct OpenArtifactRequest {
  image : @tc.ImageReference
  admin_password : AdminPassword
  repositories : Array[(RepositoryName, RepositoryFormat)]
}

///|
/// The default request: the pinned image, the default admin password and no repository.
pub fn OpenArtifactRequest::OpenArtifactRequest() -> OpenArtifactRequest {
  {
    image: @tc.ImageReference(default_image) catch {
      _ => panic()
    },
    admin_password: AdminPassword(default_admin_password) catch {
      _ => panic()
    },
    repositories: [],
  }
}

///|
pub fn OpenArtifactRequest::with_image(
  self : OpenArtifactRequest,
  image : @tc.ImageReference,
) -> OpenArtifactRequest {
  { ..self, image, }
}

///|
/// Sets the password of the user `admin`.
pub fn OpenArtifactRequest::with_admin_password(
  self : OpenArtifactRequest,
  admin_password : AdminPassword,
) -> OpenArtifactRequest {
  { ..self, admin_password, }
}

///|
/// Adds a hosted repository that the runtime creates when the server is ready. A second repository with
/// the same name replaces the first.
pub fn OpenArtifactRequest::with_repository(
  self : OpenArtifactRequest,
  name : RepositoryName,
  format : RepositoryFormat,
) -> OpenArtifactRequest {
  let repositories = self.repositories.filter(r => r.0 != name)
  repositories.push((name, format))
  { ..self, repositories, }
}

///|
pub fn OpenArtifactRequest::image(
  self : OpenArtifactRequest,
) -> @tc.ImageReference {
  self.image
}

///|
pub fn OpenArtifactRequest::admin_password(
  self : OpenArtifactRequest,
) -> AdminPassword {
  self.admin_password
}

///|
pub fn OpenArtifactRequest::repositories(
  self : OpenArtifactRequest,
) -> ArrayView[(RepositoryName, RepositoryFormat)] {
  self.repositories
}

///|
/// The request of the database container: the PostgreSQL module default, on `network` with the alias
/// `openartifact-db`.
pub fn database_request(
  network : @tc.NetworkName,
) -> @tc.ContainerRequest raise {
  @postgres.PostgresRequest()
  .with_database(@tc.DatabaseName(database_name))
  .with_user(@tc.DatabaseUser(database_name))
  .with_password(@tc.DatabasePassword(database_name))
  .to_container_request()
  .with_network(network, aliases=[@tc.NetworkAlias(database_alias)])
}

///|
/// Lower-case hexadecimal of `bytes`.
pub fn hex(bytes : BytesView) -> String {
  let digits = "0123456789abcdef"
  let out = StringBuilder()
  for b in bytes {
    let v = b.to_int()
    out.write_char(digits.get_char(v >> 4).unwrap())
    out.write_char(digits.get_char(v & 15).unwrap())
  }
  out.to_string()
}

///|
/// The environment of the server container. `keys` holds 64 random bytes: the first 32 make the
/// encryption key, the last 32 the login-state key.
pub fn OpenArtifactRequest::environment(
  self : OpenArtifactRequest,
  keys : Bytes,
) -> Array[(String, String)] raise OpenArtifactSettingError {
  if keys.length() != key_bytes {
    raise WrongKeyBytes(keys.length())
  }
  [
    ("SERVER_HOST", "0.0.0.0"),
    ("SERVER_PORT", http_port.to_string()),
    ("DB_DRIVER", "postgres"),
    ("DB_HOST", database_alias),
    ("DB_PORT", "5432"),
    ("DB_USER", database_name),
    ("DB_PASSWORD", database_name),
    ("DB_NAME", database_name),
    ("DB_SSLMODE", "disable"),
    ("STORAGE_BACKEND", "filesystem"),
    ("STORAGE_PATH", "/tmp/openartifact/artifacts"),
    ("OPENARTIFACT_SECRET_KEY", hex(keys[0:32])),
    ("AUTH_HMAC_KEY", hex(keys[32:64])),
    ("OPENARTIFACT_BOOTSTRAP_ADMIN_PASSWORD", self.admin_password.to_string()),
  ]
}

///|
/// The request of the server container on `network`. It is ready when `GET /ready` answers 200.
pub fn OpenArtifactRequest::to_container_request(
  self : OpenArtifactRequest,
  network : @tc.NetworkName,
  keys : Bytes,
) -> @tc.ContainerRequest raise {
  let port = @tc.ExposedPort(http_port)
  let mut request = @tc.ContainerRequest(self.image)
    .with_exposed_port(port)
    .with_network(network)
  for entry in self.environment(keys) {
    request = request.with_env_text(entry.0, entry.1)
  }
  request.with_wait(@tc.WaitStrategy::http(@tc.HttpPath("/ready"), port))
}

///|
/// Raised when the server refuses a setup call after it is ready.
#derive(Debug)
pub(all) suberror OpenArtifactApiError {
  /// The admin login failed.
  LoginFailed(status~ : Int32, message~ : String)
  /// The server did not create a repository.
  RepositoryCreateFailed(name~ : String, status~ : Int32, message~ : String)
  /// The server did not create the access token.
  TokenCreateFailed(status~ : Int32, message~ : String)
}

///|
/// The two cookies of a login session.
#derive(Eq, Debug)
pub(all) struct LoginSession {
  session : String
  csrf : String
}

///|
/// The value of the cookie `name` in one `Set-Cookie` header, such as `oa_csrf=abc; Path=/`.
fn cookie_value(header : String, name : String) -> String? {
  let pair = match header.split(";").next() {
    Some(first) => first.trim(chars=" ")
    None => return None
  }
  let prefix = "\{name}="
  if pair.has_prefix(prefix) {
    Some(pair[prefix.length():].to_owned())
  } else {
    None
  }
}

///|
/// The login session from the headers of a login answer, or `None` when a cookie is missing.
pub fn login_session(headers : ArrayView[(String, String)]) -> LoginSession? {
  let mut session = None
  let mut csrf = None
  for header in headers {
    if header.0.to_lower() != "set-cookie" {
      continue
    }
    if cookie_value(header.1, "oa_session") is Some(value) {
      session = Some(value)
    }
    if cookie_value(header.1, "oa_csrf") is Some(value) {
      csrf = Some(value)
    }
  }
  match (session, csrf) {
    (Some(session), Some(csrf)) => Some({ session, csrf, })
    _ => None
  }
}

///|
/// The headers that a call in the login session sends.
pub fn LoginSession::headers(self : LoginSession) -> Array[(String, String)] {
  [
    ("Cookie", "oa_session=\{self.session}; oa_csrf=\{self.csrf}"),
    ("X-CSRF-Token", self.csrf),
  ]
}

///|
/// The body of `POST /api/v1/auth/login`.
pub fn login_body(password : AdminPassword) -> Bytes {
  let body : Json = {
    "username": Json::string(admin_user),
    "password": Json::string(password.to_string()),
  }
  @utf8.encode(body.stringify())
}

///|
/// The body of `POST /api/v1/repositories` for a hosted repository.
pub fn repository_body(
  name : RepositoryName,
  format : RepositoryFormat,
) -> Bytes {
  let body : Json = {
    "name": Json::string(name.name),
    "format": Json::string(format.to_string()),
  }
  @utf8.encode(body.stringify())
}

///|
/// The body of `POST /api/v1/auth/tokens` for the access token of the admin user.
pub fn token_body() -> Bytes {
  let body : Json = {
    "name": Json::string(token_name),
    "kind": Json::string("access"),
  }
  @utf8.encode(body.stringify())
}

///|
fn parse_json(text : String) -> Json? {
  let json = @json.parse(text) catch { _ => return None }
  Some(json)
}

///|
/// The message of an error answer: its `error` field, else the whole text.
pub fn error_message(text : String) -> String {
  match parse_json(text) {
    Some({ "error": String(message), .. }) => message
    _ => text
  }
}

///|
/// The token of a token answer.
pub fn decode_token(
  status : Int32,
  text : String,
) -> String raise OpenArtifactApiError {
  if status == 200 || status == 201 {
    if parse_json(text) is Some({ "token": String(token), .. }) {
      return token
    }
  }
  raise TokenCreateFailed(status~, message=error_message(text))
}

///|
/// Checks the answer of a repository creation.
pub fn check_repository_created(
  name : RepositoryName,
  status : Int32,
  text : String,
) -> Unit raise OpenArtifactApiError {
  if status != 200 && status != 201 {
    raise RepositoryCreateFailed(
      name=name.name,
      status~,
      message=error_message(text),
    )
  }
}

///|
/// What a test needs to use a running server. The fields are private: make a value with
/// `OpenArtifactConnection(host, port, admin_password, access_token, repositories)`.
#derive(Eq, Debug)
struct OpenArtifactConnection {
  host : String
  port : Int32
  admin_password : AdminPassword
  access_token : String
  repositories : Array[RepositoryName]
}

///|
/// A connection to the server at `host` on the mapped `port`. `repositories` are the initial repositories,
/// in the order of the request. Raises `InvalidPort` when `port` is not 1 to 65535.
pub fn OpenArtifactConnection::OpenArtifactConnection(
  host : String,
  port : Int32,
  admin_password : AdminPassword,
  access_token : String,
  repositories : ArrayView[RepositoryName],
) -> OpenArtifactConnection raise OpenArtifactSettingError {
  if port < 1 || port > 65535 {
    raise InvalidPort(port)
  }
  {
    host,
    port,
    admin_password,
    access_token,
    repositories: repositories.to_owned(),
  }
}

///|
/// The host of the mapped port.
pub fn OpenArtifactConnection::host(self : OpenArtifactConnection) -> String {
  self.host
}

///|
/// The mapped port of `8080/tcp`.
pub fn OpenArtifactConnection::port(self : OpenArtifactConnection) -> Int32 {
  self.port
}

///|
/// The admin user, `admin`.
pub fn OpenArtifactConnection::admin_user(_ : OpenArtifactConnection) -> String {
  admin_user
}

///|
pub fn OpenArtifactConnection::admin_password(
  self : OpenArtifactConnection,
) -> AdminPassword {
  self.admin_password
}

///|
/// An access token of the admin user, for `Authorization: Bearer <token>`.
pub fn OpenArtifactConnection::access_token(
  self : OpenArtifactConnection,
) -> String {
  self.access_token
}

///|
/// The initial repositories, in the order of the request.
pub fn OpenArtifactConnection::repositories(
  self : OpenArtifactConnection,
) -> ArrayView[RepositoryName] {
  self.repositories
}

///|
/// `http://<host>:<mapped port>`.
pub fn OpenArtifactConnection::base_url(
  self : OpenArtifactConnection,
) -> String {
  let host = if self.host.contains(":") { "[\{self.host}]" } else { self.host }
  "http://\{host}:\{self.port}"
}

///|
/// `<base URL>/repos/<name>/`.
pub fn OpenArtifactConnection::repository_url(
  self : OpenArtifactConnection,
  name : RepositoryName,
) -> String {
  "\{self.base_url()}/repos/\{name.to_string()}/"
}

///|
/// The URL of each initial repository, with its name.
pub fn OpenArtifactConnection::repository_urls(
  self : OpenArtifactConnection,
) -> Array[(RepositoryName, String)] {
  self.repositories.map(name => (name, self.repository_url(name)))
}
