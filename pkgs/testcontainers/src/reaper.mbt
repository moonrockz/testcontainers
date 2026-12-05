///|
/// The Ryuk image that the library uses when `TESTCONTAINERS_RYUK_CONTAINER_IMAGE` is not set.
pub let default_ryuk_image : String = "testcontainers/ryuk:0.14.0"

///|
/// The socket path that Ryuk mounts when `TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE` is not set.
pub let default_docker_socket : String = "/var/run/docker.sock"

///|
/// The settings of the resource reaper, read from the environment once when a session starts.
#derive(Eq, Debug)
pub(all) struct ReaperSettings {
  /// `TESTCONTAINERS_RYUK_DISABLED` is `true`.
  disabled : Bool
  /// The Ryuk image.
  image : ImageReference
  /// `TESTCONTAINERS_RYUK_CONTAINER_PRIVILEGED` is `true`.
  privileged : Bool
  /// The Docker socket on the Docker host, which Ryuk mounts at `/var/run/docker.sock`.
  socket_path : String
}

///|
fn is_true(value : String?) -> Bool {
  match value {
    Some(text) => text.trim().to_lower() == "true"
    None => false
  }
}

///|
/// The reaper settings from the environment.
pub fn ReaperSettings::from_env(
  env : (String) -> String?,
) -> ReaperSettings raise ImageReferenceError {
  let image = match env("TESTCONTAINERS_RYUK_CONTAINER_IMAGE") {
    Some(text) if !text.trim().is_empty() =>
      ImageReference(text.trim().to_owned())
    _ => ImageReference(default_ryuk_image)
  }
  let socket_path = match env("TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE") {
    Some(path) if !path.trim().is_empty() => path.trim().to_owned()
    _ => default_docker_socket
  }
  {
    disabled: is_true(env("TESTCONTAINERS_RYUK_DISABLED")),
    image,
    privileged: is_true(env("TESTCONTAINERS_RYUK_CONTAINER_PRIVILEGED")),
    socket_path,
  }
}

///|
/// The line that registers the label filter of a session with Ryuk.
pub fn ryuk_filter_line(session_id : String) -> String {
  "label=\{session_id_label}=\{session_id}\n"
}
