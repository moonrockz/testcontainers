///|
/// The Ollama image that the module starts by default. The README names the same tag.
pub let default_image : String = "ollama/ollama:0.40.21"

///|
/// The port of the native Ollama API and the OpenAI-compatible API.
pub let http_port : Int32 = 11434

///|
/// The longest model name that the module accepts.
pub let max_model_name_length : Int32 = 200

///|
/// The default time that the runtime waits for one model pull.
pub fn default_pull_timeout() -> @tc.Duration {
  @tc.Duration::seconds(600) catch {
    _ => panic()
  }
}

///|
/// Raised when a request setting is not valid.
#derive(Eq, Debug)
pub(all) suberror OllamaSettingError {
  /// The model name does not follow the name rule of the module.
  InvalidModelName(String)
  /// The port of a connection is not 1 to 65535.
  InvalidPort(Int32)
}

///|
/// The name of a model, such as `all-minilm`, `smollm2:135m` or `hf.co/org/model:Q4_K_M`.
#derive(Eq, Debug)
struct OllamaModel {
  name : String
}

///|
fn is_name_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
}

///|
fn is_name_char(c : Char) -> Bool {
  is_name_start(c) || c == '.' || c == '_' || c == '-' || c == ':' || c == '/'
}

///|
/// A model name of 1 to 200 characters that starts with a letter or a digit and has only letters, digits,
/// `.`, `_`, `-`, `:` and `/`. Raises `InvalidModelName` for any other name.
pub fn OllamaModel::OllamaModel(
  name : String,
) -> OllamaModel raise OllamaSettingError {
  let valid = name.length() >= 1 &&
    name.length() <= max_model_name_length &&
    name.iter().all(is_name_char) &&
    name.get_char(0) is Some(first) &&
    is_name_start(first)
  if !valid {
    raise InvalidModelName(name)
  }
  { name, }
}

///|
/// The name as the caller wrote it.
pub fn OllamaModel::to_string(self : OllamaModel) -> String {
  self.name
}

///|
pub impl Show for OllamaModel with fn output(self, logger) {
  logger.write_string(self.name)
}

///|
/// The name with its tag. A name without a tag gets `:latest`, as the Ollama server does. The tag is the
/// part after the last `:` that comes after the last `/`.
pub fn OllamaModel::full_name(self : OllamaModel) -> String {
  let name = self.name
  let last_slash = name.rev_find("/").unwrap_or(-1)
  match name.rev_find(":") {
    Some(colon) if colon > last_slash => name
    _ => name + ":latest"
  }
}

///|
/// A request for an Ollama server and the models that it pulls at start.
#derive(Eq, Debug)
struct OllamaRequest {
  image : @tc.ImageReference
  models : Array[OllamaModel]
  pull_timeout : @tc.Duration
}

///|
/// The default request: the pinned image, no model, and the default pull timeout.
pub fn OllamaRequest::OllamaRequest() -> OllamaRequest {
  {
    image: @tc.ImageReference(default_image) catch {
      _ => panic()
    },
    models: [],
    pull_timeout: default_pull_timeout(),
  }
}

///|
pub fn OllamaRequest::with_image(
  self : OllamaRequest,
  image : @tc.ImageReference,
) -> OllamaRequest {
  { ..self, image, }
}

///|
/// Adds a model that the runtime pulls when the server is ready. A model that the request already holds,
/// with or without the `latest` tag, keeps its place.
pub fn OllamaRequest::with_model(
  self : OllamaRequest,
  model : OllamaModel,
) -> OllamaRequest {
  if self.models.iter().any(m => m.full_name() == model.full_name()) {
    return self
  }
  let models = self.models.copy()
  models.push(model)
  { ..self, models, }
}

///|
/// Adds each model of `models`, in order, as `with_model` does.
pub fn OllamaRequest::with_models(
  self : OllamaRequest,
  models : ArrayView[OllamaModel],
) -> OllamaRequest {
  let mut request = self
  for model in models {
    request = request.with_model(model)
  }
  request
}

///|
/// Sets how long the runtime waits for each model pull. The default is `default_pull_timeout()`.
pub fn OllamaRequest::with_pull_timeout(
  self : OllamaRequest,
  pull_timeout : @tc.Duration,
) -> OllamaRequest {
  { ..self, pull_timeout, }
}

///|
pub fn OllamaRequest::image(self : OllamaRequest) -> @tc.ImageReference {
  self.image
}

///|
/// The models of the request, in the order of their first addition.
pub fn OllamaRequest::models(self : OllamaRequest) -> ArrayView[OllamaModel] {
  self.models
}

///|
pub fn OllamaRequest::pull_timeout(self : OllamaRequest) -> @tc.Duration {
  self.pull_timeout
}

///|
/// The container request: the image with `11434/tcp`, ready when `GET /` answers 200.
pub fn OllamaRequest::to_container_request(
  self : OllamaRequest,
) -> @tc.ContainerRequest {
  // The port and the path are constants that are always valid.
  let port = @tc.ExposedPort(http_port) catch { _ => panic() }
  let path = @tc.HttpPath("/") catch { _ => panic() }
  @tc.ContainerRequest(self.image)
  .with_exposed_port(port)
  .with_wait(@tc.WaitStrategy::http(path, port))
}

///|
/// Raised when the server does not pull a model of the request.
#derive(Eq, Debug)
pub(all) suberror OllamaPullError {
  /// The server refused the pull. `message` is the `error` field of the answer, else its text.
  PullFailed(model~ : String, status~ : Int32, message~ : String)
  /// The pull did not finish before the pull timeout.
  PullTimedOut(model~ : String)
}

///|
/// The body of `POST /api/pull` for `model`, with one answer at the end.
pub fn pull_body(model : OllamaModel) -> Bytes {
  let body : Json = { "model": Json::string(model.name), "stream": false }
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
    _ => text.trim().to_owned()
  }
}

///|
/// Checks the answer of a pull: status 200 with `{"status":"success"}` is success.
pub fn check_pulled(
  model : OllamaModel,
  status : Int32,
  text : String,
) -> Unit raise OllamaPullError {
  if status == 200 && parse_json(text) is Some({ "status": "success", .. }) {
    return
  }
  raise PullFailed(model=model.name, status~, message=error_message(text))
}

///|
/// Where a running server is and the models that it pulled. The fields are private: make a value with
/// `OllamaConnection(host, port, models)`.
#derive(Eq, Debug)
struct OllamaConnection {
  host : String
  port : Int32
  models : Array[OllamaModel]
}

///|
/// A connection to the server at `host` on the mapped `port`, with the pulled `models` in the order of the
/// request. Raises `InvalidPort` when `port` is not 1 to 65535.
pub fn OllamaConnection::OllamaConnection(
  host : String,
  port : Int32,
  models : ArrayView[OllamaModel],
) -> OllamaConnection raise OllamaSettingError {
  if port < 1 || port > 65535 {
    raise InvalidPort(port)
  }
  { host, port, models: models.to_owned(), }
}

///|
/// The host of the mapped port.
pub fn OllamaConnection::host(self : OllamaConnection) -> String {
  self.host
}

///|
/// The mapped port of `11434/tcp`.
pub fn OllamaConnection::port(self : OllamaConnection) -> Int32 {
  self.port
}

///|
/// The pulled models, in the order of the request.
pub fn OllamaConnection::models(
  self : OllamaConnection,
) -> ArrayView[OllamaModel] {
  self.models
}

///|
/// `http://<host>:<mapped port>`.
pub fn OllamaConnection::base_url(self : OllamaConnection) -> String {
  let host = if self.host.contains(":") { "[\{self.host}]" } else { self.host }
  "http://\{host}:\{self.port}"
}

///|
/// `<base URL>/v1`, the OpenAI-compatible API.
pub fn OllamaConnection::openai_url(self : OllamaConnection) -> String {
  "\{self.base_url()}/v1"
}
