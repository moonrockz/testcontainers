///|
/// The step of a container start.
#derive(Eq, Debug)
pub(all) enum StartStep {
  Pull
  Create
  Copy
  Start
  Wait
}

///|
pub fn StartStep::to_string(self : StartStep) -> String {
  match self {
    Pull => "pull"
    Create => "create"
    Copy => "copy"
    Start => "start"
    Wait => "wait"
  }
}

///|
/// The number of log lines that a start error keeps.
pub let start_error_log_lines : Int32 = 50

///|
/// Raised by container operations.
#derive(Debug)
pub(all) suberror ContainerError {
  /// A step of the start failed. The container was removed if it was created. `logs` holds the last log
  /// lines of the container, when it was created.
  StartFailed(
    image~ : String,
    step~ : StartStep,
    message~ : String,
    logs~ : Array[String],
  )
  /// The wait strategy did not succeed before its timeout, or the container exited. `strategy` names the
  /// checks that were not satisfied.
  NotReady(
    image~ : String,
    strategy~ : String,
    elapsed_ms~ : Int32,
    exit_code~ : Int32?,
    reason~ : String,
    logs~ : Array[String],
  )
  /// The wait strategy needs a health check, and the container has none.
  NoHealthCheck(image~ : String)
  /// The request did not expose the port.
  PortNotExposed(String)
  /// The container was stopped and removed, so the operation is not possible.
  ContainerRemoved(String)
}

///|
/// The result of a command in a container.
#derive(Eq, Debug)
pub(all) struct ExecResult {
  exit_code : Int32
  stdout : String
  stderr : String
}

///|
/// A running container. After `stop`, each operation raises `ContainerRemoved`.
pub struct Container {
  priv session : Session
  priv id : String
  priv request : @tc.ContainerRequest
  priv ports : Array[(@tc.ExposedPort, Int32)]
  priv mut removed : Bool
}

///|
/// The container identifier.
pub fn Container::id(self : Container) -> String {
  self.id
}

///|
/// The request that started the container.
pub fn Container::request(self : Container) -> @tc.ContainerRequest {
  self.request
}

///|
/// The session of the container.
pub fn Container::session(self : Container) -> Session {
  self.session
}

///|
fn Container::check_live(self : Container) -> Unit raise ContainerError {
  if self.removed {
    raise ContainerRemoved(self.id)
  }
}

///|
/// The host where the mapped ports are.
pub fn Container::host(self : Container) -> String raise ContainerError {
  self.check_live()
  self.session.client.host
}

///|
/// The host port that the Docker Engine published for an exposed port.
pub fn Container::mapped_port(
  self : Container,
  port : @tc.ExposedPort,
) -> Int32 raise ContainerError {
  self.check_live()
  for entry in self.ports {
    if entry.0 == port {
      return entry.1
    }
  }
  raise PortNotExposed(port.to_string())
}

///|
/// Runs a command in the container and gives its exit code, standard output and standard error.
pub async fn Container::exec(
  self : Container,
  command : @tc.CommandLine,
) -> ExecResult {
  self.check_live()
  exec_in(self.session.client, self.id, command.arguments())
}

///|
async fn exec_in(
  client : DockerClient,
  id : String,
  arguments : Array[String],
) -> ExecResult {
  let created = client.send(@engine.exec_create(id, arguments))
  @engine.expect_status(created, "create exec", [201])
  let exec_id = @engine.decode_id(created, "create exec")
  let started = client.send(@engine.exec_start(exec_id))
  @engine.expect_status(started, "start exec", [200])
  let output = @engine.demultiplex(started.body())
  let inspected = client.send(@engine.exec_inspect(exec_id))
  @engine.expect_status(inspected, "inspect exec", [200])
  let state = @engine.decode_exec_inspect(inspected)
  {
    exit_code: state.exit_code.unwrap_or(-1),
    stdout: output.stdout_text(),
    stderr: output.stderr_text(),
  }
}

///|
/// The standard output and the standard error that the container wrote so far.
pub async fn Container::logs(self : Container) -> @engine.StreamOutput {
  self.check_live()
  container_logs(self.session.client, self.id)
}

///|
async fn container_logs(
  client : DockerClient,
  id : String,
) -> @engine.StreamOutput {
  let response = client.send(@engine.container_logs(id))
  @engine.expect_status(response, "read logs", [200])
  @engine.demultiplex(response.body())
}

///|
fn tar_entries(files : ArrayView[@tc.ContainerFile]) -> Array[@engine.TarEntry] {
  files
  .iter()
  .map(file => @engine.TarEntry::{
    // A container path is absolute; the archive is extracted at `/`.
    path: file.path().to_string()[1:].to_owned(),
    mode: file.mode().bits(),
    content: file.content(),
  })
  .collect()
}

///|
async fn copy_files(
  client : DockerClient,
  id : String,
  files : ArrayView[@tc.ContainerFile],
) -> Unit {
  if files.is_empty() {
    return
  }
  let archive = @engine.tar_archive(tar_entries(files))
  let response = client.send(@engine.archive_put(id, archive))
  @engine.expect_status(response, "copy files", [200])
}

///|
/// Writes a file into the running container.
pub async fn Container::copy_file(
  self : Container,
  file : @tc.ContainerFile,
) -> Unit {
  self.check_live()
  copy_files(self.session.client, self.id, [file])
}

///|
/// Stops and removes the container and its anonymous volumes. A second call does nothing, and a container
/// that another process removed is not an error. The Docker Engine kills the container, because a test
/// container holds no data to keep.
pub async fn Container::stop(self : Container) -> Unit {
  if self.removed {
    return
  }
  // Mark the container removed only after the Docker Engine removed it. When the removal fails, a later
  // `stop` or the end of the session tries again.
  remove_container(self.session.client, self.id)
  self.removed = true
  self.session.forget_container(self.id)
}

///|
/// Whether the container was stopped.
pub fn Container::is_removed(self : Container) -> Bool {
  self.removed
}

///|
/// The create body for a request: the request contents, the session labels and the first network.
pub fn create_spec(
  request : @tc.ContainerRequest,
  session_labels : ArrayView[(String, String)],
) -> @engine.CreateSpec {
  let labels = request
    .labels()
    .iter()
    .map(l => (l.0.to_string(), l.1))
    .collect()
  labels.append(session_labels.to_owned())
  let network = match request.networks().get(0) {
    Some(attachment) =>
      Some(@engine.EndpointSpec::{
        network: attachment.network().to_string(),
        aliases: attachment.aliases().iter().map(a => a.to_string()).collect(),
      })
    None => None
  }
  {
    image: request.image().to_string(),
    cmd: request.command().map(c => c.arguments()),
    entrypoint: request.entrypoint().map(c => c.arguments()),
    env: request.env().iter().map(e => "\{e.0.to_string()}=\{e.1}").collect(),
    labels,
    exposed_ports: request
    .exposed_ports()
    .iter()
    .map(p => p.to_string())
    .collect(),
    binds: [],
    privileged: false,
    network,
    healthcheck: request
    .health_probe()
    .map(probe => {
      command: probe.command().arguments(),
      interval_ms: probe.interval().milliseconds(),
      retries: probe.retries(),
    }),
    auto_remove: false,
  }
}

///|
/// Pulls the image when the pull policy requires it.
async fn pull_image(client : DockerClient, image : @tc.ImageReference) -> Unit {
  let response = client.send(@engine.image_pull(image.name(), image.version()))
  @engine.expect_status(response, "pull image", [200])
  @engine.check_pull_progress(response, image.to_string())
}

///|
/// Pulls `image` when `policy` requires it.
async fn ensure_image(
  client : DockerClient,
  image : @tc.ImageReference,
  policy : @tc.PullPolicy,
) -> Unit {
  match policy {
    Always => pull_image(client, image)
    IfMissing => {
      let found = client.send(@engine.image_inspect(image.to_string()))
      match found.status() {
        200 => ()
        404 => pull_image(client, image)
        _ => @engine.expect_status(found, "inspect image", [200, 404])
      }
    }
  }
}

///|
/// The published host port of each exposed port, from an inspect answer. An IPv4 binding comes first.
fn published_ports(
  request : @tc.ContainerRequest,
  inspect : @engine.ContainerInspect,
) -> Array[(@tc.ExposedPort, Int32)] {
  let ports = []
  for port in request.exposed_ports() {
    let key = port.to_string()
    for entry in inspect.ports {
      if entry.0 == key {
        let bindings = entry.1
        let preferred = match
          bindings.iter().find_first(b => !b.host_ip.contains(":")) {
          Some(binding) => Some(binding)
          None => bindings.get(0)
        }
        if preferred is Some(binding) {
          ports.push((port, binding.host_port))
        }
      }
    }
  }
  ports
}

///|
async fn inspect_container(
  client : DockerClient,
  id : String,
) -> @engine.ContainerInspect {
  let response = client.send(@engine.container_inspect(id))
  @engine.expect_status(response, "inspect container", [200])
  @engine.decode_container_inspect(response)
}

///|
async fn connect_networks(
  client : DockerClient,
  id : String,
  request : @tc.ContainerRequest,
) -> Unit {
  // The create call joins the first network; the others join before start.
  for attachment in request.networks().iter().drop(1) {
    let response = client.send(
      @engine.network_connect(
        attachment.network().to_string(),
        id,
        attachment.aliases().iter().map(a => a.to_string()).collect(),
      ),
    )
    @engine.expect_status(response, "connect network", [200])
  }
}

///|
/// The last log lines of a container, or none when they cannot be read.
async fn tail_logs(client : DockerClient, id : String) -> Array[String] {
  try {
    let output = container_logs(client, id)
    @tc.last_lines(
      output.stdout_text() + output.stderr_text(),
      start_error_log_lines,
    )
  } catch {
    _ => []
  }
}

///|
fn failure_message(error : Error) -> String {
  match error {
    @engine.EngineStatus(message~, status~, ..) =>
      "\{message} (status \{status})"
    @engine.PullFailed(message~, ..) => message
    other => other.to_string()
  }
}

///|
/// Starts a container for `request` in `session`: pulls the image as the pull policy requires, creates the
/// container with the session labels, copies the request files, starts it, runs `after_start` and
/// waits for its wait strategy. When a step fails, it removes the container and raises `StartFailed`,
/// `NotReady` or `NoHealthCheck`.
pub async fn Container::start(
  session : Session,
  request : @tc.ContainerRequest,
  after_start? : async (Container) -> Unit,
) -> Container {
  let client = session.client
  let image = request.image().to_string()
  let mut step = Pull
  let mut created : String? = None
  try {
    ensure_image(client, request.image(), request.pull_policy())
    step = Create
    let response = client.send(
      @engine.container_create(create_spec(request, session.labels)),
    )
    @engine.expect_status(response, "create container", [201])
    let id = @engine.decode_id(response, "create container")
    created = Some(id)
    session.track_container(id)
    connect_networks(client, id, request)
    step = Copy
    copy_files(client, id, request.files())
    step = Start
    let started = client.send(@engine.container_start(id))
    @engine.expect_status(started, "start container", [204, 304])
    let inspect = inspect_container(client, id)
    let container = {
      session,
      id,
      request,
      ports: published_ports(request, inspect),
      removed: false,
    }
    if after_start is Some(hook) {
      hook(container)
    }
    step = Wait
    match request.effective_wait() {
      Some(strategy) => wait_until_ready(container, strategy)
      None => wait_until_running(container)
    }
    container
  } catch {
    error => {
      let logs = match created {
        Some(id) => {
          let logs = tail_logs(client, id)
          @async.protect_from_cancel(() => {
            remove_container(client, id) catch {
              _ => ()
            }
          })
          session.forget_container(id)
          logs
        }
        None => []
      }
      match error {
        NotReady(..) | NoHealthCheck(..) => raise error
        _ =>
          raise StartFailed(
            image~,
            step~,
            message=failure_message(error),
            logs~,
          )
      }
    }
  }
}

///|
/// Starts a container, runs `body` with it, and stops and removes the container when `body` returns, raises
/// an error or is cancelled.
pub async fn[X] with_container(
  session : Session,
  request : @tc.ContainerRequest,
  body : async (Container) -> X,
  after_start? : async (Container) -> Unit,
) -> X {
  let container = Container::start(session, request, after_start?)
  defer @async.protect_from_cancel(() => container.stop() catch { _ => () })
  body(container)
}
