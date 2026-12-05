///|
/// A test session: the Docker client, the session identifier and labels, and the resources that the session
/// created. When the session ends, it removes each resource that still exists.
pub struct Session {
  client : DockerClient
  id : String
  labels : Array[(String, String)]
  priv containers : Array[String]
  priv networks : Array[String]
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
/// Starts a session: finds the Docker Engine, checks that it answers, and makes the identifier.
pub async fn Session::start() -> Session {
  let client = connect()
  Session::for_client(client)
}

///|
/// Starts a session that uses `client`.
pub fn Session::for_client(client : DockerClient) -> Session raise {
  let id = new_session_id()
  {
    client,
    id,
    labels: @tc.session_labels(id),
    containers: [],
    networks: [],
    closed: false,
  }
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
fn Session::track_container(self : Session, id : String) -> Unit {
  self.containers.push(id)
}

///|
fn Session::forget_container(self : Session, id : String) -> Unit {
  self.containers.retain(c => c != id)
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
/// exists. It removes all that it can, and then raises the first error.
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
