///|
/// An immutable description of a container to start: the image, the exposed ports, the environment, the
/// command, the entrypoint, the labels, the files to copy before start, the networks, the pull policy and
/// the wait strategy. A request does no I/O. Each method that adds a part gives a new request and leaves
/// this one unchanged.
#derive(Eq, Debug)
struct ContainerRequest {
  image : ImageReference
  exposed_ports : Array[ExposedPort]
  env : Array[(EnvName, String)]
  command : CommandLine?
  entrypoint : CommandLine?
  labels : Array[(LabelKey, String)]
  files : Array[ContainerFile]
  networks : Array[NetworkAttachment]
  pull_policy : PullPolicy
  wait : WaitStrategy?
  health_probe : HealthProbe?
}

///|
/// A request for `image` with no other parts and the pull policy `IfMissing`.
pub fn ContainerRequest::ContainerRequest(
  image : ImageReference,
) -> ContainerRequest {
  {
    image,
    exposed_ports: [],
    env: [],
    command: None,
    entrypoint: None,
    labels: [],
    files: [],
    networks: [],
    pull_policy: IfMissing,
    wait: None,
    health_probe: None,
  }
}

///|
/// A request for the image that `text` names, such as `nginx:1.29-alpine`.
pub fn ContainerRequest::from_image(
  text : String,
) -> ContainerRequest raise ImageReferenceError {
  ContainerRequest(ImageReference(text))
}

///|
/// The same request with `port` exposed. Exposing a port two times has no effect.
pub fn ContainerRequest::with_exposed_port(
  self : ContainerRequest,
  port : ExposedPort,
) -> ContainerRequest {
  if self.exposed_ports.contains(port) {
    return self
  }
  let exposed_ports = self.exposed_ports.copy()
  exposed_ports.push(port)
  { ..self, exposed_ports, }
}

///|
/// The same request with the port of `text`, such as `5432` or `53/udp`, exposed.
pub fn ContainerRequest::with_exposed_port_text(
  self : ContainerRequest,
  text : String,
) -> ContainerRequest raise PortError {
  self.with_exposed_port(ExposedPort::parse(text))
}

///|
/// The same request with the environment variable `name` set to `value`. A later value replaces an earlier one.
pub fn ContainerRequest::with_env(
  self : ContainerRequest,
  name : EnvName,
  value : String,
) -> ContainerRequest {
  let env = self.env.filter(entry => entry.0 != name)
  env.push((name, value))
  { ..self, env, }
}

///|
/// The same request with the environment variable `name` set to `value`, after `name` is parsed.
pub fn ContainerRequest::with_env_text(
  self : ContainerRequest,
  name : String,
  value : String,
) -> ContainerRequest raise EnvNameError {
  self.with_env(EnvName(name), value)
}

///|
/// The same request with the command that the image runs replaced by `command`.
pub fn ContainerRequest::with_command(
  self : ContainerRequest,
  command : CommandLine,
) -> ContainerRequest {
  { ..self, command: Some(command), }
}

///|
/// The same request with the entrypoint of the image replaced by `entrypoint`.
pub fn ContainerRequest::with_entrypoint(
  self : ContainerRequest,
  entrypoint : CommandLine,
) -> ContainerRequest {
  { ..self, entrypoint: Some(entrypoint), }
}

///|
/// The same request with the label `key` set to `value`. A later value replaces an earlier one.
pub fn ContainerRequest::with_label(
  self : ContainerRequest,
  key : LabelKey,
  value : String,
) -> ContainerRequest {
  let labels = self.labels.filter(entry => entry.0 != key)
  labels.push((key, value))
  { ..self, labels, }
}

///|
/// The same request with the label `key` set to `value`, after `key` is parsed.
pub fn ContainerRequest::with_label_text(
  self : ContainerRequest,
  key : String,
  value : String,
) -> ContainerRequest raise LabelKeyError {
  self.with_label(LabelKey(key), value)
}

///|
/// The same request with `file` copied into the container before it starts. A later file with the same path
/// replaces an earlier one.
pub fn ContainerRequest::with_file(
  self : ContainerRequest,
  file : ContainerFile,
) -> ContainerRequest {
  let files = self.files.filter(f => f.path != file.path)
  files.push(file)
  { ..self, files, }
}

///|
/// The same request with the container attached to `network` before it starts, with `aliases`. A later
/// attachment to the same network replaces an earlier one.
pub fn ContainerRequest::with_network(
  self : ContainerRequest,
  network : NetworkName,
  aliases~ : ArrayView[NetworkAlias] = [],
) -> ContainerRequest {
  let networks = self.networks.filter(n => n.network != network)
  networks.push({ network, aliases: aliases.to_owned(), })
  { ..self, networks, }
}

///|
/// The same request with another pull policy.
pub fn ContainerRequest::with_pull_policy(
  self : ContainerRequest,
  policy : PullPolicy,
) -> ContainerRequest {
  { ..self, pull_policy: policy, }
}

///|
/// The same request with `wait` as its wait strategy.
pub fn ContainerRequest::with_wait(
  self : ContainerRequest,
  wait : WaitStrategy,
) -> ContainerRequest {
  { ..self, wait: Some(wait), }
}

///|
pub fn ContainerRequest::image(self : ContainerRequest) -> ImageReference {
  self.image
}

///|
pub fn ContainerRequest::exposed_ports(
  self : ContainerRequest,
) -> ArrayView[ExposedPort] {
  self.exposed_ports[:]
}

///|
pub fn ContainerRequest::env(
  self : ContainerRequest,
) -> ArrayView[(EnvName, String)] {
  self.env[:]
}

///|
/// The value of the environment variable `name`, when the request sets it.
pub fn ContainerRequest::env_value(
  self : ContainerRequest,
  name : EnvName,
) -> String? {
  for entry in self.env {
    if entry.0 == name {
      return Some(entry.1)
    }
  }
  None
}

///|
pub fn ContainerRequest::command(self : ContainerRequest) -> CommandLine? {
  self.command
}

///|
pub fn ContainerRequest::entrypoint(self : ContainerRequest) -> CommandLine? {
  self.entrypoint
}

///|
pub fn ContainerRequest::labels(
  self : ContainerRequest,
) -> ArrayView[(LabelKey, String)] {
  self.labels[:]
}

///|
pub fn ContainerRequest::files(
  self : ContainerRequest,
) -> ArrayView[ContainerFile] {
  self.files[:]
}

///|
pub fn ContainerRequest::networks(
  self : ContainerRequest,
) -> ArrayView[NetworkAttachment] {
  self.networks[:]
}

///|
pub fn ContainerRequest::pull_policy(self : ContainerRequest) -> PullPolicy {
  self.pull_policy
}

///|
/// The wait strategy that the request sets, if any.
pub fn ContainerRequest::wait(self : ContainerRequest) -> WaitStrategy? {
  self.wait
}

///|
/// Adds a Docker health check to the container, in place of the health check of the image.
pub fn ContainerRequest::with_health_probe(
  self : ContainerRequest,
  probe : HealthProbe,
) -> ContainerRequest {
  { ..self, health_probe: Some(probe), }
}

///|
/// The health check that the request adds, if any.
pub fn ContainerRequest::health_probe(self : ContainerRequest) -> HealthProbe? {
  self.health_probe
}

///|
/// The wait strategy to use: the one that the request sets; else a listening-port strategy for the first
/// exposed port; else `None`, which means ready when the container runs.
pub fn ContainerRequest::effective_wait(
  self : ContainerRequest,
) -> WaitStrategy? {
  match self.wait {
    Some(wait) => Some(wait)
    None =>
      match self.exposed_ports {
        [first, ..] => Some(WaitStrategy::listening_port(first))
        [] => None
      }
  }
}
