///|
/// The image that the module starts by default. The README names the same tag.
pub let default_image : String = "nginx:1.29.8-alpine"

///|
/// The HTTP port in the container.
pub let http_port : Int32 = 80

///|
/// The web root of the image.
pub let web_root : String = "/usr/share/nginx/html"

///|
/// The server configuration file of the image, which `with_config` replaces.
pub let config_path : String = "/etc/nginx/conf.d/default.conf"

///|
/// Raised when a content path is not a path under the web root.
#derive(Eq, Debug)
pub(all) suberror WebPathError {
  /// The path is empty, starts with `/`, or has an empty, `.` or `..` segment.
  InvalidWebPath(String)
}

///|
/// A path relative to the web root, such as `data/items.json`. It cannot leave the web root.
#derive(Eq, Debug)
struct WebPath {
  path : String
}

///|
pub fn WebPath::WebPath(text : String) -> WebPath raise WebPathError {
  if text.is_empty() || text.has_prefix("/") {
    raise InvalidWebPath(text)
  }
  for segment in text.split("/") {
    if segment.is_empty() || segment == "." || segment == ".." {
      raise InvalidWebPath(text)
    }
  }
  { path: text, }
}

///|
pub fn WebPath::to_string(self : WebPath) -> String {
  self.path
}

///|
pub impl Show for WebPath with fn output(self, logger) {
  logger.write_string(self.path)
}

///|
/// A request for an NGINX container: content files under the web root and an optional server
/// configuration.
#derive(Eq, Debug)
struct NginxRequest {
  image : @tc.ImageReference
  files : Array[(WebPath, Bytes)]
  config : String?
}

///|
/// The default NGINX request: the image with its default page.
pub fn NginxRequest::NginxRequest() -> NginxRequest {
  {
    image: @tc.ImageReference(default_image) catch {
      _ => panic()
    },
    files: [],
    config: None,
  }
}

///|
pub fn NginxRequest::with_image(
  self : NginxRequest,
  image : @tc.ImageReference,
) -> NginxRequest {
  { ..self, image, }
}

///|
/// Adds a file under the web root. A second file with the same path replaces the first.
pub fn NginxRequest::with_file(
  self : NginxRequest,
  path : WebPath,
  content : Bytes,
) -> NginxRequest {
  let files = self.files.filter(f => f.0 != path)
  files.push((path, content))
  { ..self, files, }
}

///|
/// Adds a text file under the web root, from a path text.
pub fn NginxRequest::with_text_file(
  self : NginxRequest,
  path : String,
  content : String,
) -> NginxRequest raise WebPathError {
  self.with_file(WebPath(path), @utf8.encode(content))
}

///|
/// Uses `config` in place of the default server configuration of the image.
pub fn NginxRequest::with_config(
  self : NginxRequest,
  config : String,
) -> NginxRequest {
  { ..self, config: Some(config), }
}

///|
pub fn NginxRequest::image(self : NginxRequest) -> @tc.ImageReference {
  self.image
}

///|
pub fn NginxRequest::files(self : NginxRequest) -> ArrayView[(WebPath, Bytes)] {
  self.files
}

///|
pub fn NginxRequest::config(self : NginxRequest) -> String? {
  self.config
}

///|
/// The container request. The server is ready when an HTTP request to port 80 gives any response.
pub fn NginxRequest::to_container_request(
  self : NginxRequest,
) -> @tc.ContainerRequest raise {
  let port = @tc.ExposedPort(http_port)
  let mut request = @tc.ContainerRequest(self.image).with_exposed_port(port)
  for file in self.files {
    request = request.with_file(
      @tc.ContainerFile(@tc.ContainerPath("\{web_root}/\{file.0}"), file.1),
    )
  }
  if self.config is Some(config) {
    request = request.with_file(
      @tc.ContainerFile(@tc.ContainerPath(config_path), @utf8.encode(config)),
    )
  }
  request.with_wait(
    @tc.WaitStrategy::http(
      @tc.HttpPath("/"),
      port,
      accepted=@tc.AcceptedStatus::any(),
    ),
  )
}

///|
/// Where a running NGINX server is.
#derive(Eq, Debug)
pub(all) struct NginxConnection {
  host : String
  port : Int32
}

///|
/// `http://<host>:<mapped port>`.
pub fn NginxConnection::base_url(self : NginxConnection) -> String {
  let host = if self.host.contains(":") { "[\{self.host}]" } else { self.host }
  "http://\{host}:\{self.port}"
}
