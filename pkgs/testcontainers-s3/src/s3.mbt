///|
/// The S3Mock image that the module starts by default. The README names the same tag.
pub let default_s3mock_image : String = "adobe/s3mock:4.12.4"

///|
/// The RustFS image that the module starts by default. The README names the same tag.
pub let default_rustfs_image : String = "rustfs/rustfs:1.0.7"

///|
/// The S3 port of S3Mock (HTTP).
pub let s3mock_port : Int32 = 9090

///|
/// The S3 port of RustFS.
pub let rustfs_port : Int32 = 9000

///|
/// The region that the module gives to clients.
pub let region : String = "us-east-1"

///|
/// The environment variable of S3Mock that lists the buckets to create at start.
pub let s3mock_initial_buckets_variable : String = "COM_ADOBE_TESTING_S3MOCK_STORE_INITIAL_BUCKETS"

///|
/// Raised when a bucket name breaks the S3 bucket naming rules.
#derive(Eq, Debug)
pub(all) suberror BucketNameError {
  InvalidBucketName(name~ : String, reason~ : String)
}

///|
/// A bucket name that follows the S3 bucket naming rules.
#derive(Eq, Debug)
struct BucketName {
  name : String
}

///|
fn is_lower_or_digit(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
}

///|
fn looks_like_ip_address(text : String) -> Bool {
  let parts : Array[String] = text.split(".").map(p => p.to_owned()).collect()
  parts.length() == 4 &&
  parts
  .iter()
  .all(p => !p.is_empty() && p.iter().all(c => c >= '0' && c <= '9'))
}

///|
/// A bucket name: 3 to 63 characters of lower-case letters, digits, dots and hyphens, that starts and ends
/// with a letter or a digit, has no two dots next to each other, is not an IP address, does not start with
/// `xn--` or `sthree-`, and does not end with `-s3alias` or `--ol-s3`.
pub fn BucketName::BucketName(
  name : String,
) -> BucketName raise BucketNameError {
  let fail_with = reason => raise InvalidBucketName(name~, reason~)
  if name.length() < 3 || name.length() > 63 {
    fail_with("a bucket name has 3 to 63 characters")
  }
  for c in name {
    if !(is_lower_or_digit(c) || c == '.' || c == '-') {
      fail_with(
        "a bucket name has only lower-case letters, digits, dots and hyphens",
      )
    }
  }
  let first = name.get_char(0).unwrap()
  let last = name.get_char(name.length() - 1).unwrap()
  if !is_lower_or_digit(first) || !is_lower_or_digit(last) {
    fail_with("a bucket name starts and ends with a letter or a digit")
  }
  if name.contains("..") {
    fail_with("a bucket name has no two dots next to each other")
  }
  if looks_like_ip_address(name) {
    fail_with("a bucket name is not an IP address")
  }
  if name.has_prefix("xn--") || name.has_prefix("sthree-") {
    fail_with("a bucket name does not start with xn-- or sthree-")
  }
  if name.has_suffix("-s3alias") || name.has_suffix("--ol-s3") {
    fail_with("a bucket name does not end with -s3alias or --ol-s3")
  }
  { name, }
}

///|
pub fn BucketName::to_string(self : BucketName) -> String {
  self.name
}

///|
pub impl Show for BucketName with fn output(self, logger) {
  logger.write_string(self.name)
}

///|
/// Raised when a credential is not valid.
#derive(Eq, Debug)
pub(all) suberror CredentialError {
  /// The access key has fewer than 3 characters.
  AccessKeyTooShort(Int32)
  /// The secret key has fewer than 8 characters.
  SecretKeyTooShort(Int32)
}

///|
/// An access key of at least 3 characters.
#derive(Eq, Debug)
struct AccessKey {
  key : String
}

///|
pub fn AccessKey::AccessKey(key : String) -> AccessKey raise CredentialError {
  if key.length() < 3 {
    raise AccessKeyTooShort(key.length())
  }
  { key, }
}

///|
pub fn AccessKey::to_string(self : AccessKey) -> String {
  self.key
}

///|
/// A secret key of at least 8 characters.
#derive(Eq, Debug)
struct SecretKey {
  key : String
}

///|
pub fn SecretKey::SecretKey(key : String) -> SecretKey raise CredentialError {
  if key.length() < 8 {
    raise SecretKeyTooShort(key.length())
  }
  { key, }
}

///|
pub fn SecretKey::to_string(self : SecretKey) -> String {
  self.key
}

///|
/// The access key that the module gives by default.
pub let default_access_key : String = "test"

///|
/// The secret key that the module gives by default.
pub let default_secret_key : String = "test-secret"

///|
/// A request that the S3 runtime can start: each backend gives its container request, its S3 port and
/// the credentials for clients.
pub(open) trait S3Request {
  fn container_request(Self) -> @tc.ContainerRequest raise
  fn s3_port(Self) -> Int32
  fn access_key(Self) -> String
  fn secret_key(Self) -> String
}

///|
/// A request for S3Mock, the default backend. S3Mock accepts any credentials and can create buckets at
/// start.
#derive(Eq, Debug)
struct S3MockRequest {
  image : @tc.ImageReference
  buckets : Array[BucketName]
}

///|
/// The default S3 request: S3Mock with no initial bucket.
pub fn S3MockRequest::S3MockRequest() -> S3MockRequest {
  {
    image: @tc.ImageReference(default_s3mock_image) catch {
      _ => panic()
    },
    buckets: [],
  }
}

///|
pub fn S3MockRequest::with_image(
  self : S3MockRequest,
  image : @tc.ImageReference,
) -> S3MockRequest {
  { ..self, image, }
}

///|
/// Adds buckets that S3Mock creates before the container is ready.
pub fn S3MockRequest::with_initial_buckets(
  self : S3MockRequest,
  buckets : ArrayView[BucketName],
) -> S3MockRequest {
  let all = self.buckets.copy()
  for bucket in buckets {
    if !all.contains(bucket) {
      all.push(bucket)
    }
  }
  { ..self, buckets: all, }
}

///|
pub fn S3MockRequest::buckets(self : S3MockRequest) -> ArrayView[BucketName] {
  self.buckets
}

///|
/// S3Mock is ready when `GET /` (ListBuckets) answers with a success status.
pub impl S3Request for S3MockRequest with fn container_request(self) {
  let port = @tc.ExposedPort(s3mock_port)
  let mut request = @tc.ContainerRequest(self.image).with_exposed_port(port)
  if !self.buckets.is_empty() {
    request = request.with_env_text(
      s3mock_initial_buckets_variable,
      self.buckets.map(b => b.name).join(","),
    )
  }
  request.with_wait(@tc.WaitStrategy::http(@tc.HttpPath("/"), port))
}

///|
pub impl S3Request for S3MockRequest with fn s3_port(_) {
  s3mock_port
}

///|
pub impl S3Request for S3MockRequest with fn access_key(_) {
  default_access_key
}

///|
pub impl S3Request for S3MockRequest with fn secret_key(_) {
  default_secret_key
}

///|
/// A request for RustFS, which checks credentials. It has no initial buckets: creating them needs signed
/// S3 requests.
#derive(Eq, Debug)
struct RustFsRequest {
  image : @tc.ImageReference
  access_key : AccessKey
  secret_key : SecretKey
}

///|
/// A RustFS request with the default credentials.
pub fn RustFsRequest::RustFsRequest() -> RustFsRequest {
  {
    image: @tc.ImageReference(default_rustfs_image) catch {
      _ => panic()
    },
    access_key: { key: default_access_key, },
    secret_key: { key: default_secret_key, },
  }
}

///|
pub fn RustFsRequest::with_image(
  self : RustFsRequest,
  image : @tc.ImageReference,
) -> RustFsRequest {
  { ..self, image, }
}

///|
/// Sets the credentials that the server checks.
pub fn RustFsRequest::with_credentials(
  self : RustFsRequest,
  access_key : AccessKey,
  secret_key : SecretKey,
) -> RustFsRequest {
  { ..self, access_key, secret_key, }
}

///|
/// RustFS is ready when `GET /health/ready` answers with a success status. `GET /health` succeeds before the
/// S3 API can answer; `/health/ready` waits until the storage and IAM are ready.
pub impl S3Request for RustFsRequest with fn container_request(self) {
  let port = @tc.ExposedPort(rustfs_port)
  @tc.ContainerRequest(self.image)
  .with_exposed_port(port)
  .with_env_text("RUSTFS_ACCESS_KEY", self.access_key.key)
  .with_env_text("RUSTFS_SECRET_KEY", self.secret_key.key)
  .with_wait(@tc.WaitStrategy::http(@tc.HttpPath("/health/ready"), port))
}

///|
pub impl S3Request for RustFsRequest with fn s3_port(_) {
  rustfs_port
}

///|
pub impl S3Request for RustFsRequest with fn access_key(self) {
  self.access_key.key
}

///|
pub impl S3Request for RustFsRequest with fn secret_key(self) {
  self.secret_key.key
}

///|
/// What an S3 client needs: the endpoint, the region, the credentials, and that bucket addresses must be
/// path-style (`http://host:port/bucket/key`).
#derive(Eq, Debug)
pub(all) struct S3Connection {
  host : String
  port : Int32
  region : String
  access_key : String
  secret_key : String
  path_style : Bool
}

///|
/// `http://<host>:<mapped port>`.
pub fn S3Connection::endpoint_url(self : S3Connection) -> String {
  let host = if self.host.contains(":") { "[\{self.host}]" } else { self.host }
  "http://\{host}:\{self.port}"
}
