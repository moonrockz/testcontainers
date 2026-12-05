///|
/// The Engine API version in each request path. Docker Engine 25 and later accept it.
pub let api_version : String = "v1.44"

///|
/// One Docker Engine API request: the verb, the path with its query, and an optional body with its type.
#derive(Eq, Debug)
pub(all) struct EngineRequest {
  verb : HttpMethod
  target : String
  body : Bytes?
  content_type : String?
}

///|
/// Raised when the Docker Engine refuses a request or answers with something that is not expected.
#derive(Eq, Debug)
pub(all) suberror EngineError {
  /// The response has a status that the operation does not accept. `message` is the message of the Docker
  /// Engine, or the body text.
  EngineStatus(operation~ : String, status~ : Int32, message~ : String)
  /// The body is not the JSON that the operation expects.
  MalformedEngineResponse(operation~ : String, detail~ : String)
  /// An image pull reported an error in its progress stream.
  PullFailed(image~ : String, message~ : String)
}

///|
fn versioned(path : String) -> String {
  "/\{api_version}\{path}"
}

///|
let unreserved : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"

///|
/// Percent-encodes `text` for a query value: every byte except letters, digits, `-`, `.`, `_` and `~`.
pub fn query_escape(text : String) -> String {
  let builder = StringBuilder()
  let hex = "0123456789ABCDEF"
  for byte in @utf8.encode(text) {
    let c = byte.to_int().unsafe_to_char()
    if byte.to_int() < 128 && unreserved.contains_char(c) {
      builder.write_char(c)
    } else {
      builder.write_char('%')
      builder.write_char(hex[byte.to_int() >> 4].unsafe_to_char())
      builder.write_char(hex[byte.to_int() & 15].unsafe_to_char())
    }
  }
  builder.to_string()
}

///|
fn json_request(verb : HttpMethod, path : String, body : Json) -> EngineRequest {
  {
    verb,
    target: versioned(path),
    body: Some(@utf8.encode(body.stringify())),
    content_type: Some("application/json"),
  }
}

///|
fn plain_request(verb : HttpMethod, path : String) -> EngineRequest {
  { verb, target: versioned(path), body: None, content_type: None, }
}

///|
/// `GET /_ping`: the answer is `OK` when the Docker Engine runs.
pub fn ping() -> EngineRequest {
  plain_request(Get, "/_ping")
}

///|
/// `GET /images/<name>/json`: 200 when the Docker Engine has the image, 404 when it does not.
pub fn image_inspect(reference : String) -> EngineRequest {
  plain_request(Get, "/images/\{reference}/json")
}

///|
/// `POST /images/create`: pulls `from_image` with `tag`, which can also be a digest. The answer is a stream
/// of JSON progress lines.
pub fn image_pull(from_image : String, tag : String) -> EngineRequest {
  plain_request(
    Post,
    "/images/create?fromImage=\{query_escape(from_image)}&tag=\{query_escape(tag)}",
  )
}

///|
/// A network that a container joins at create, with its aliases.
#derive(Eq, Debug)
pub(all) struct EndpointSpec {
  network : String
  aliases : Array[String]
}

///|
/// A health check for a container create request: the command runs with `CMD`, every `interval_ms`.
#derive(Eq, Debug)
pub(all) struct HealthcheckSpec {
  command : Array[String]
  interval_ms : Int32
  retries : Int32
}

///|
/// The body of a container create request, in wire form. The caller gives values that are already valid.
#derive(Eq, Debug)
pub(all) struct CreateSpec {
  image : String
  cmd : Array[String]?
  entrypoint : Array[String]?
  env : Array[String]
  labels : Array[(String, String)]
  exposed_ports : Array[String]
  binds : Array[String]
  privileged : Bool
  network : EndpointSpec?
  healthcheck : HealthcheckSpec?
  /// The Docker Engine removes the container when it exits.
  auto_remove : Bool
}

///|
fn strings(values : Array[String]) -> Json {
  Json::array(values.map(v => Json::string(v)))
}

///|
/// `POST /containers/create`: each exposed port is published on a random host port.
pub fn container_create(spec : CreateSpec) -> EngineRequest {
  let exposed : Map[String, Json] = Map([])
  let bindings : Map[String, Json] = Map([])
  for port in spec.exposed_ports {
    exposed[port] = Json::object({})
    bindings[port] = Json::array([{ "HostIp": "", "HostPort": "" }])
  }
  let labels : Map[String, Json] = Map([])
  for entry in spec.labels {
    labels[entry.0] = Json::string(entry.1)
  }
  let host_config : Map[String, Json] = {
    "PortBindings": Json::object(bindings),
    "Privileged": if spec.privileged {
      Json::boolean(true)
    } else {
      Json::boolean(false)
    },
  }
  if spec.auto_remove {
    host_config["AutoRemove"] = Json::boolean(true)
  }
  if !spec.binds.is_empty() {
    host_config["Binds"] = strings(spec.binds)
  }
  let body : Map[String, Json] = {
    "Image": Json::string(spec.image),
    "Env": strings(spec.env),
    "Labels": Json::object(labels),
    "ExposedPorts": Json::object(exposed),
    "HostConfig": Json::object(host_config),
  }
  if spec.cmd is Some(cmd) {
    body["Cmd"] = strings(cmd)
  }
  if spec.entrypoint is Some(entrypoint) {
    body["Entrypoint"] = strings(entrypoint)
  }
  if spec.healthcheck is Some(check) {
    let probe = ["CMD"]
    probe.append(check.command)
    // The Docker Engine reads durations in nanoseconds.
    let interval = check.interval_ms.to_double() * 1000000.0
    body["Healthcheck"] = {
      "Test": strings(probe),
      "Interval": Json::number(interval),
      "Retries": Json::number(check.retries.to_double()),
    }
  }
  if spec.network is Some(endpoint) {
    let endpoints : Map[String, Json] = Map([])
    endpoints[endpoint.network] = { "Aliases": strings(endpoint.aliases) }
    body["NetworkingConfig"] = { "EndpointsConfig": Json::object(endpoints) }
  }
  json_request(Post, "/containers/create", Json::object(body))
}

///|
/// `POST /containers/<id>/start`.
pub fn container_start(id : String) -> EngineRequest {
  plain_request(Post, "/containers/\{id}/start")
}

///|
/// `GET /containers/<id>/json`.
pub fn container_inspect(id : String) -> EngineRequest {
  plain_request(Get, "/containers/\{id}/json")
}

///|
/// `POST /containers/<id>/stop?t=<seconds>`.
pub fn container_stop(id : String, timeout_seconds : Int32) -> EngineRequest {
  plain_request(Post, "/containers/\{id}/stop?t=\{timeout_seconds}")
}

///|
/// `DELETE /containers/<id>?force=true&v=true`: removes the container and its anonymous volumes.
pub fn container_remove(id : String) -> EngineRequest {
  plain_request(Delete, "/containers/\{id}?force=true&v=true")
}

///|
/// `GET /containers/<id>/logs?stdout=1&stderr=1`: a multiplexed stream for a container without a TTY.
pub fn container_logs(id : String) -> EngineRequest {
  plain_request(Get, "/containers/\{id}/logs?stdout=1&stderr=1")
}

///|
/// `PUT /containers/<id>/archive?path=/`: extracts a tar archive at the root of the container.
pub fn archive_put(id : String, archive : Bytes) -> EngineRequest {
  {
    verb: Put,
    target: versioned("/containers/\{id}/archive?path=%2F"),
    body: Some(archive),
    content_type: Some("application/x-tar"),
  }
}

///|
/// `POST /containers/<id>/exec`: makes a command that attaches standard output and standard error.
pub fn exec_create(id : String, command : Array[String]) -> EngineRequest {
  json_request(Post, "/containers/\{id}/exec", {
    "AttachStdout": true,
    "AttachStderr": true,
    "Tty": false,
    "Cmd": strings(command),
  })
}

///|
/// `POST /exec/<id>/start`: runs the command. The answer is its multiplexed output, until the command ends.
pub fn exec_start(exec_id : String) -> EngineRequest {
  json_request(Post, "/exec/\{exec_id}/start", { "Detach": false, "Tty": false })
}

///|
/// `GET /exec/<id>/json`.
pub fn exec_inspect(exec_id : String) -> EngineRequest {
  plain_request(Get, "/exec/\{exec_id}/json")
}

///|
/// `POST /networks/create`: a bridge network with `labels`.
pub fn network_create(
  name : String,
  labels : Array[(String, String)],
) -> EngineRequest {
  let label_map : Map[String, Json] = Map([])
  for entry in labels {
    label_map[entry.0] = Json::string(entry.1)
  }
  json_request(Post, "/networks/create", {
    "Name": Json::string(name),
    "Driver": "bridge",
    "Labels": Json::object(label_map),
  })
}

///|
/// `POST /networks/<id>/connect`: connects a container with aliases.
pub fn network_connect(
  network_id : String,
  container_id : String,
  aliases : Array[String],
) -> EngineRequest {
  json_request(Post, "/networks/\{network_id}/connect", {
    "Container": Json::string(container_id),
    "EndpointConfig": { "Aliases": strings(aliases) },
  })
}

///|
/// `DELETE /networks/<id>`.
pub fn network_remove(network_id : String) -> EngineRequest {
  plain_request(Delete, "/networks/\{network_id}")
}

///|
/// The message of a Docker error body `{"message": "..."}`, or the body text.
pub fn error_message(response : HttpResponse) -> String {
  let text = response.text()
  match parse_json(text) {
    Some({ "message": String(message), .. }) => message
    _ => text.trim().to_owned()
  }
}

///|
/// Raises `EngineStatus` when the status of `response` is not in `accepted`.
pub fn expect_status(
  response : HttpResponse,
  operation : String,
  accepted : ArrayView[Int32],
) -> Unit raise EngineError {
  if !accepted.contains(response.status()) {
    raise EngineStatus(
      operation~,
      status=response.status(),
      message=error_message(response),
    )
  }
}

///|
fn parse_json(text : StringView) -> Json? {
  Some(@json.parse(text)) catch {
    _ => None
  }
}

///|
fn parse_body(
  response : HttpResponse,
  operation : String,
) -> Json raise EngineError {
  @json.parse(response.text()) catch {
    error => raise MalformedEngineResponse(operation~, detail=error.to_string())
  }
}

///|
/// The `Id` of a create answer for containers, execs and networks.
pub fn decode_id(
  response : HttpResponse,
  operation : String,
) -> String raise EngineError {
  match parse_body(response, operation) {
    { "Id": String(id), .. } => id
    _ => raise MalformedEngineResponse(operation~, detail="no Id")
  }
}

///|
/// One published binding of an exposed port.
#derive(Eq, Debug)
pub(all) struct PortBinding {
  host_ip : String
  host_port : Int32
}

///|
/// The state of a container from an inspect answer.
#derive(Eq, Debug)
pub(all) struct ContainerInspect {
  id : String
  name : String
  status : String
  running : Bool
  exit_code : Int32
  /// `starting`, `healthy` or `unhealthy`, or `None` when the container has no health check.
  health : String?
  /// For each exposed port, such as `80/tcp`, its published bindings.
  ports : Array[(String, Array[PortBinding])]
  /// For each network, its name and the address of the container on it.
  networks : Array[(String, String)]
}

///|
fn json_int(value : Json) -> Int32? {
  match value {
    Number(n, ..) => Some(n.to_int())
    _ => None
  }
}

///|
/// Decodes a container inspect answer.
pub fn decode_container_inspect(
  response : HttpResponse,
) -> ContainerInspect raise EngineError {
  let operation = "inspect container"
  let json = parse_body(response, operation)
  guard json
    is {
      "Id": String(id),
      "Name": String(name),
      "State": Object(state),
      "NetworkSettings": Object(network_settings),
      ..
    } else {
    raise MalformedEngineResponse(
      operation~,
      detail="no Id, Name, State or NetworkSettings",
    )
  }
  let status = match state.get("Status") {
    Some(String(s)) => s
    _ => ""
  }
  let running = state.get("Running") is Some(True)
  let exit_code = match state.get("ExitCode") {
    Some(value) => json_int(value).unwrap_or(0)
    None => 0
  }
  let health = match state.get("Health") {
    Some({ "Status": String(s), .. }) => Some(s)
    _ => None
  }
  let ports = []
  if network_settings.get("Ports") is Some(Object(port_map)) {
    for port, bindings in port_map {
      let published = []
      if bindings is Array(items) {
        for item in items {
          if item is { "HostPort": String(text), .. } &&
            parse_decimal(text) is Some(host_port) {
            let host_ip = match item {
              { "HostIp": String(ip), .. } => ip
              _ => ""
            }
            published.push({ host_ip, host_port, })
          }
        }
      }
      ports.push((port, published))
    }
  }
  let networks = []
  if network_settings.get("Networks") is Some(Object(network_map)) {
    for network, settings in network_map {
      let address = match settings {
        { "IPAddress": String(ip), .. } => ip
        _ => ""
      }
      networks.push((network, address))
    }
  }
  { id, name, status, running, exit_code, health, ports, networks, }
}

///|
/// The state of a command from an exec inspect answer.
#derive(Eq, Debug)
pub(all) struct ExecInspect {
  running : Bool
  exit_code : Int32?
}

///|
/// Decodes an exec inspect answer.
pub fn decode_exec_inspect(
  response : HttpResponse,
) -> ExecInspect raise EngineError {
  let operation = "inspect exec"
  match parse_body(response, operation) {
    Object(fields) => {
      let running = fields.get("Running") is Some(True)
      let exit_code = match fields.get("ExitCode") {
        Some(value) => json_int(value)
        None => None
      }
      { running, exit_code, }
    }
    _ => raise MalformedEngineResponse(operation~, detail="not an object")
  }
}

///|
/// Checks the progress stream of an image pull. Each line is a JSON object; a line with `error` means that
/// the pull failed.
pub fn check_pull_progress(
  response : HttpResponse,
  image : String,
) -> Unit raise EngineError {
  for line in response.text().split("\n") {
    let line = line.trim()
    if line.is_empty() {
      continue
    }
    match parse_json(line) {
      Some({ "error": String(message), .. }) =>
        raise PullFailed(image~, message~)
      Some({ "errorDetail": { "message": String(message), .. }, .. }) =>
        raise PullFailed(image~, message~)
      _ => ()
    }
  }
}
