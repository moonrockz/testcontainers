///|
/// A test session: the Docker client, the session identifier and labels, the resource reaper, and the
/// resources that the session created. When the session ends, it removes each resource that still exists.
pub struct Session {
  client : DockerClient
  id : String
  priv labels : Array[(String, String)]
  priv containers : Array[String]
  priv networks : Array[String]
  priv mut network_counter : Int32
  priv mut reaper : Reaper?
  priv mut closed : Bool
}

///|
/// Raised when a session cannot start.
#derive(Debug)
pub(all) suberror SessionError {
  /// The random source of the operating system did not give 16 bytes.
  NoRandomSource
}

///|
/// Makes a new session identifier from 16 random bytes.
pub fn new_session_id() -> String raise {
  guard @env.rand(16) is Some(bytes) else { raise NoRandomSource }
  @tc.session_id_from_bytes(bytes)
}

///|
/// Starts a session: finds the Docker Engine, checks that it answers, makes the identifier and starts the
/// resource reaper as the environment says.
pub async fn Session::start() -> Session {
  Session::open(connect())
}

///|
/// Starts a session that uses `client`. The reaper settings come from the environment unless `reaper` is
/// given.
pub async fn Session::open(
  client : DockerClient,
  reaper? : @tc.ReaperSettings,
) -> Session {
  let settings = match reaper {
    Some(settings) => settings
    None => @tc.ReaperSettings::from_env(@env.get_env_var)
  }
  let id = new_session_id()
  let session = {
    client,
    id,
    labels: @tc.session_labels(id),
    containers: [],
    networks: [],
    network_counter: 0,
    reaper: None,
    closed: false,
  }
  if !settings.disabled {
    session.reaper = Some(start_reaper(client, id, settings))
  }
  session
}

///|
/// The Docker client of the session.
pub fn Session::client(self : Session) -> DockerClient {
  self.client
}

///|
/// The session identifier: 32 lower-case hexadecimal characters.
pub fn Session::id(self : Session) -> String {
  self.id
}

///|
/// The labels that the session puts on each container and network. The resource reaper removes the
/// resources that have them.
pub fn Session::labels(self : Session) -> ArrayView[(String, String)] {
  self.labels
}

///|
/// The resource reaper of the session, or `None` when it is disabled.
pub fn Session::reaper(self : Session) -> Reaper? {
  self.reaper
}

///|
fn Session::track_container(self : Session, id : String) -> Unit {
  self.containers.push(id)
}

///|
fn Session::forget_container(self : Session, id : String) -> Unit {
  self.containers.retain(c => c != id)
}

///|
fn Session::track_network(self : Session, id : String) -> Unit {
  self.networks.push(id)
}

///|
fn Session::forget_network(self : Session, id : String) -> Unit {
  self.networks.retain(n => n != id)
}

///|
fn Session::next_network_number(self : Session) -> Int32 {
  self.network_counter += 1
  self.network_counter
}

///|
/// Removes a container and its anonymous volumes. A container that does not exist is not an error.
async fn remove_container(client : DockerClient, id : String) -> Unit {
  let response = client.send(@engine.container_remove(id))
  @engine.expect_status(response, "remove container", [204, 404, 409])
}

///|
/// Removes a network. A network that does not exist is not an error.
async fn remove_network(client : DockerClient, id : String) -> Unit {
  let response = client.send(@engine.network_remove(id))
  @engine.expect_status(response, "remove network", [204, 404])
}

///|
/// Ends the session: removes each container and then each network that the session created and that still
/// exists, and then closes the reaper. It removes all that it can, and then raises the first error.
pub async fn Session::close(self : Session) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  let mut first_error : Error? = None
  for id in self.containers.copy() {
    remove_container(self.client, id) catch {
      error => if first_error is None { first_error = Some(error) }
    }
  }
  self.containers.clear()
  for id in self.networks.copy() {
    remove_network(self.client, id) catch {
      error => if first_error is None { first_error = Some(error) }
    }
  }
  self.networks.clear()
  if self.reaper is Some(reaper) {
    reaper.close() catch {
      error => if first_error is None { first_error = Some(error) }
    }
  }
  if first_error is Some(error) {
    raise error
  }
}

///|
/// Runs `body` in a new session and ends the session when `body` returns, raises an error or is cancelled.
pub async fn[X] with_session(body : async (Session) -> X) -> X {
  let session = Session::start()
  defer @async.protect_from_cancel(() => session.close() catch { _ => () })
  body(session)
}
