///|
/// A running Ollama server that has the models of its request.
pub struct OllamaContainer {
  container : @tc_runtime.Container
  connection : @ollama.OllamaConnection
}

///|
/// The server container.
pub fn OllamaContainer::container(
  self : OllamaContainer,
) -> @tc_runtime.Container {
  self.container
}

///|
/// The base URL, the OpenAI-compatible URL and the pulled models.
pub fn OllamaContainer::connection(
  self : OllamaContainer,
) -> @ollama.OllamaConnection {
  self.connection
}

///|
/// `http://<host>:<mapped port>`.
pub fn OllamaContainer::base_url(self : OllamaContainer) -> String {
  self.connection.base_url()
}

///|
/// `<base URL>/v1`.
pub fn OllamaContainer::openai_url(self : OllamaContainer) -> String {
  self.connection.openai_url()
}

///|
/// Removes the container. A second call does nothing.
pub async fn OllamaContainer::stop(self : OllamaContainer) -> Unit {
  self.container.stop()
}

///|
/// Pulls `model` on the server and raises `PullFailed` or `PullTimedOut` when it does not succeed.
async fn pull(
  host : String,
  port : Int32,
  model : @ollama.OllamaModel,
  timeout : @tc.Duration,
) -> Unit {
  let answer = @async.with_timeout(
    timeout.milliseconds(),
    () => {
      @tc_runtime.http_request(
        host,
        port,
        Post,
        "/api/pull",
        body=@ollama.pull_body(model),
        content_type="application/json",
      )
    },
    error=@ollama.PullTimedOut(model=model.to_string()),
  )
  @ollama.check_pulled(model, answer.status(), answer.text())
}

///|
/// Starts an Ollama server in `session` and, when it is ready, pulls each model of the request in order.
/// When a pull fails, it removes the container and raises `PullFailed` or `PullTimedOut`.
pub async fn run(
  session : @tc_runtime.Session,
  request : @ollama.OllamaRequest,
) -> OllamaContainer {
  let container = @tc_runtime.Container::start(
    session,
    request.to_container_request(),
  )
  errdefer @async.protect_from_cancel(() => container.stop() catch { _ => () })
  let host = container.host()
  let port = container.mapped_port(@tc.ExposedPort(@ollama.http_port))
  for model in request.models() {
    pull(host, port, model, request.pull_timeout())
  }
  let connection = @ollama.OllamaConnection::{
    host,
    port,
    models: request.models().iter().map(m => m.to_string()).collect(),
  }
  { container, connection, }
}

///|
/// Starts an Ollama server with the models of the request, runs `body` with it, and removes the container
/// when `body` returns, raises an error or is cancelled.
pub async fn[X] with_ollama(
  session : @tc_runtime.Session,
  request : @ollama.OllamaRequest,
  body : async (OllamaContainer) -> X,
) -> X {
  let ollama = run(session, request)
  defer @async.protect_from_cancel(() => ollama.stop() catch { _ => () })
  body(ollama)
}
