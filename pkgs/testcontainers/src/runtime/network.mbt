///|
/// A Docker bridge network of a session. Containers reach each other on it by their aliases.
pub struct Network {
  priv session : Session
  priv id : String
  priv name : @tc.NetworkName
  priv mut removed : Bool
}

///|
/// The network name, for `ContainerRequest::with_network`.
pub fn Network::name(self : Network) -> @tc.NetworkName {
  self.name
}

///|
/// The network identifier.
pub fn Network::id(self : Network) -> String {
  self.id
}

///|
/// Creates a bridge network with a unique name `tc-<session id>-<n>` and the session labels.
pub async fn Network::create(session : Session) -> Network {
  let name = @tc.NetworkName(
    "tc-\{session.id}-\{session.next_network_number()}",
  )
  let response = session.client.send(
    @engine.network_create(name.to_string(), session.labels),
  )
  @engine.expect_status(response, "create network", [201])
  let id = @engine.decode_id(response, "create network")
  session.track_network(id)
  { session, id, name, removed: false, }
}

///|
/// Removes the network. A second call does nothing.
pub async fn Network::remove(self : Network) -> Unit {
  if self.removed {
    return
  }
  // Mark the network removed only after the Docker Engine removed it. When the removal fails, a later
  // `stop` or the end of the session tries again.
  remove_network(self.session.client, self.id)
  self.removed = true
  self.session.forget_network(self.id)
}

///|
/// Creates a network, runs `body` with it, and removes the network when `body` returns, raises an error or
/// is cancelled. Remove the containers on the network first; `with_container` inside `body` does that.
pub async fn[X] with_network(
  session : Session,
  body : async (Network) -> X,
) -> X {
  let network = Network::create(session)
  defer @async.protect_from_cancel(() => network.remove() catch { _ => () })
  body(network)
}
