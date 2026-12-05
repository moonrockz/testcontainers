///|
/// The Artifactory OSS image that the module starts by default. The README names the same tag.
pub let default_oss_image : String = "releases-docker.jfrog.io/jfrog/artifactory-oss:7.161.26"

///|
/// The JFrog Container Registry image that the module starts by default. The README names the same tag.
pub let default_jcr_image : String = "releases-docker.jfrog.io/jfrog/artifactory-jcr:7.161.26"

///|
/// The router port: the UI, the REST API and, on JCR, the Docker registry API.
pub let http_port : Int32 = 8082

///|
/// The network alias of the database container.
pub let database_alias : String = "artifactory-db"

///|
/// The database name, user and password. Only the server sees them.
pub let database_name : String = "artifactory"

///|
/// The admin user of the image.
pub let admin_user : String = "admin"

///|
/// The admin password of the image.
pub let admin_password : String = "password"

///|
/// The repository that the image creates at first start.
pub let example_repository : String = "example-repo-local"

///|
/// The number of random bytes that a container request needs: 32 for the master key and 32 for the join
/// key.
pub let key_bytes : Int32 = 64

///|
/// The default startup timeout. The server takes more than a minute to start on a fast machine.
pub fn startup_timeout() -> @tc.Duration {
  @tc.Duration::seconds(300) catch {
    _ => panic()
  }
}

///|
/// The edition of the server.
#derive(Eq, Debug)
pub(all) enum Edition {
  /// Artifactory OSS: Maven, Gradle, Ivy, SBT and generic repositories.
  Oss
  /// JFrog Container Registry: Docker and Helm registries.
  Jcr
}

///|
/// The license name that the server reports for the edition.
pub fn Edition::license(self : Edition) -> String {
  match self {
    Oss => "Artifactory OSS"
    Jcr => "JFrog Container Registry"
  }
}

///|
/// Raised when an Artifactory request cannot start.
#derive(Eq, Debug)
pub(all) suberror ArtifactoryError {
  /// A JCR request did not accept the JFrog EULA.
  EulaNotAccepted(image~ : String)
  /// The server did not accept the EULA acceptance.
  EulaAcceptFailed(status~ : Int32, message~ : String)
  /// A container request got another number of random bytes than `key_bytes`.
  WrongKeyBytes(Int32)
}

///|
/// A request that the Artifactory runtime can start.
pub(open) trait ArtifactoryRequest {
  /// The image of the server.
  fn image(Self) -> @tc.ImageReference
  /// The edition of the server.
  fn edition(Self) -> Edition
  /// Raises `EulaNotAccepted` when the request may not start.
  fn check_startable(Self) -> Unit raise ArtifactoryError
  /// How long the runtime waits for the server to answer its ping.
  fn startup_timeout(Self) -> @tc.Duration
}

///|
/// A request for Artifactory OSS.
#derive(Eq, Debug)
struct ArtifactoryOssRequest {
  image : @tc.ImageReference
  timeout : @tc.Duration
}

///|
/// The default OSS request.
pub fn ArtifactoryOssRequest::ArtifactoryOssRequest() -> ArtifactoryOssRequest {
  {
    image: @tc.ImageReference(default_oss_image) catch {
      _ => panic()
    },
    timeout: startup_timeout(),
  }
}

///|
pub fn ArtifactoryOssRequest::with_image(
  self : ArtifactoryOssRequest,
  image : @tc.ImageReference,
) -> ArtifactoryOssRequest {
  { ..self, image, }
}

///|
/// Sets how long the runtime waits for the server. The default is `startup_timeout()`.
pub fn ArtifactoryOssRequest::with_startup_timeout(
  self : ArtifactoryOssRequest,
  timeout : @tc.Duration,
) -> ArtifactoryOssRequest {
  { ..self, timeout, }
}

///|
pub impl ArtifactoryRequest for ArtifactoryOssRequest with fn image(self) {
  self.image
}

///|
pub impl ArtifactoryRequest for ArtifactoryOssRequest with fn edition(_) {
  Oss
}

///|
pub impl ArtifactoryRequest for ArtifactoryOssRequest with fn check_startable(_) {
  ()
}

///|
pub impl ArtifactoryRequest for ArtifactoryOssRequest with fn startup_timeout(
  self,
) {
  self.timeout
}

///|
/// A request for the JFrog Container Registry. It starts only after `accept_eula`.
#derive(Eq, Debug)
struct ArtifactoryJcrRequest {
  image : @tc.ImageReference
  eula_accepted : Bool
  timeout : @tc.Duration
}

///|
/// The default JCR request. It does not accept the JFrog EULA.
pub fn ArtifactoryJcrRequest::ArtifactoryJcrRequest() -> ArtifactoryJcrRequest {
  {
    image: @tc.ImageReference(default_jcr_image) catch {
      _ => panic()
    },
    eula_accepted: false,
    timeout: startup_timeout(),
  }
}

///|
pub fn ArtifactoryJcrRequest::with_image(
  self : ArtifactoryJcrRequest,
  image : @tc.ImageReference,
) -> ArtifactoryJcrRequest {
  { ..self, image, }
}

///|
/// Sets how long the runtime waits for the server. The default is `startup_timeout()`.
pub fn ArtifactoryJcrRequest::with_startup_timeout(
  self : ArtifactoryJcrRequest,
  timeout : @tc.Duration,
) -> ArtifactoryJcrRequest {
  { ..self, timeout, }
}

///|
/// States that the caller accepts the JFrog EULA. The runtime then accepts it on the server when the
/// server is ready.
pub fn ArtifactoryJcrRequest::accept_eula(
  self : ArtifactoryJcrRequest,
) -> ArtifactoryJcrRequest {
  { ..self, eula_accepted: true, }
}

///|
pub fn ArtifactoryJcrRequest::eula_accepted(
  self : ArtifactoryJcrRequest,
) -> Bool {
  self.eula_accepted
}

///|
pub impl ArtifactoryRequest for ArtifactoryJcrRequest with fn image(self) {
  self.image
}

///|
pub impl ArtifactoryRequest for ArtifactoryJcrRequest with fn edition(_) {
  Jcr
}

///|
pub impl ArtifactoryRequest for ArtifactoryJcrRequest with fn check_startable(
  self,
) {
  if !self.eula_accepted {
    raise EulaNotAccepted(image=self.image.to_string())
  }
}

///|
pub impl ArtifactoryRequest for ArtifactoryJcrRequest with fn startup_timeout(
  self,
) {
  self.timeout
}

///|
/// The request of the database container: the PostgreSQL module default, on `network` with the alias
/// `artifactory-db`.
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
/// The environment of the server container. `keys` holds 64 random bytes: the first 32 make the master
/// key, the last 32 the join key.
pub fn environment(
  keys : Bytes,
) -> Array[(String, String)] raise ArtifactoryError {
  if keys.length() != key_bytes {
    raise WrongKeyBytes(keys.length())
  }
  [
    ("JF_SHARED_DATABASE_TYPE", "postgresql"),
    ("JF_SHARED_DATABASE_DRIVER", "org.postgresql.Driver"),
    (
      "JF_SHARED_DATABASE_URL",
      "jdbc:postgresql://\{database_alias}:5432/\{database_name}",
    ),
    ("JF_SHARED_DATABASE_USERNAME", database_name),
    ("JF_SHARED_DATABASE_PASSWORD", database_name),
    ("JF_SHARED_SECURITY_MASTERKEY", hex(keys[0:32])),
    ("JF_SHARED_SECURITY_JOINKEY", hex(keys[32:64])),
  ]
}

///|
/// The request of the server container on `network`. It is ready when `GET /artifactory/api/system/ping`
/// answers 200, within the startup timeout of the request.
pub fn[R : ArtifactoryRequest] server_request(
  request : R,
  network : @tc.NetworkName,
  keys : Bytes,
) -> @tc.ContainerRequest raise {
  let port = @tc.ExposedPort(http_port)
  let mut container = @tc.ContainerRequest(request.image())
    .with_exposed_port(port)
    .with_network(network)
  for entry in environment(keys) {
    container = container.with_env_text(entry.0, entry.1)
  }
  container.with_wait(
    @tc.WaitStrategy::http(
      @tc.HttpPath("/artifactory/api/system/ping"),
      port,
      timeout=request.startup_timeout(),
    ),
  )
}

///|
/// The route that accepts the JFrog EULA on a JCR server.
pub let eula_accept_route : String = "/artifactory/ui/jcr/eula/accept"

///|
/// The `Authorization` value for basic authentication.
pub fn basic_authorization(user : String, password : String) -> String {
  "Basic \{@base64.encode(@utf8.encode("\{user}:\{password}"))}"
}

///|
/// The headers of the EULA acceptance call, with the admin credentials.
pub fn eula_accept_headers() -> Array[(String, String)] {
  [
    ("Authorization", basic_authorization(admin_user, admin_password)),
    ("X-Requested-With", "XMLHttpRequest"),
  ]
}

///|
/// Checks the answer of the EULA acceptance call: status 200 is success.
pub fn check_eula_accepted(
  status : Int32,
  text : String,
) -> Unit raise ArtifactoryError {
  if status != 200 {
    raise EulaAcceptFailed(status~, message=text)
  }
}

///|
/// Where a running server is and how to log in.
#derive(Eq, Debug)
pub(all) struct ArtifactoryConnection {
  host : String
  port : Int32
  edition : Edition
  admin_user : String
  admin_password : String
}

///|
/// `http://<host>:<mapped port>`.
pub fn ArtifactoryConnection::base_url(self : ArtifactoryConnection) -> String {
  let host = if self.host.contains(":") { "[\{self.host}]" } else { self.host }
  "http://\{host}:\{self.port}"
}

///|
/// `<base URL>/artifactory/api`.
pub fn ArtifactoryConnection::api_url(self : ArtifactoryConnection) -> String {
  "\{self.base_url()}/artifactory/api"
}

///|
/// `<base URL>/artifactory/example-repo-local/`, the repository that the image creates.
pub fn ArtifactoryConnection::repository_url(
  self : ArtifactoryConnection,
) -> String {
  "\{self.base_url()}/artifactory/\{example_repository}/"
}
