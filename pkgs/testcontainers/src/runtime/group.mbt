///|
/// A network and the containers on it, which live and end together: for example a server and the database
/// that only it uses. `stop` removes the containers in the reverse order of their start, and then the
/// network.
pub struct ContainerGroup {
  priv network : Network
  priv containers : Array[Container]
  /// Set when `stop` begins: the group starts no more containers.
  priv mut closed : Bool
  /// Set when `stop` removed all containers and the network.
  priv mut stopped : Bool
}

///|
/// Raised by container group operations.
#derive(Debug)
pub(all) suberror GroupError {
  /// The group is stopped or stopping, so it starts no more containers.
  GroupStopped
}

///|
/// Creates the network of a new group in `session`.
pub async fn ContainerGroup::create(session : Session) -> ContainerGroup {
  {
    network: Network::create(session),
    containers: [],
    closed: false,
    stopped: false,
  }
}

///|
/// The network of the group, for `ContainerRequest::with_network`.
pub fn ContainerGroup::network(self : ContainerGroup) -> Network {
  self.network
}

///|
/// The containers of the group, in the order of their start.
pub fn ContainerGroup::containers(
  self : ContainerGroup,
) -> ArrayView[Container] {
  self.containers
}

///|
/// Starts a container for `request` in the group. Give the request the network of the group, so the other
/// containers reach it by its aliases. When the start fails, the group stops, so that no container or the
/// network remains, and the error of the start reaches the caller. Raises `GroupStopped`, and starts
/// nothing, after `stop` began.
pub async fn ContainerGroup::start(
  self : ContainerGroup,
  request : @tc.ContainerRequest,
  after_start? : async (Container) -> Unit,
) -> Container {
  if self.closed {
    raise GroupStopped
  }
  errdefer @async.protect_from_cancel(() => self.stop() catch { _ => () })
  let container = Container::start(self.network.session, request, after_start?)
  self.containers.push(container)
  container
}

///|
/// Removes the containers in the reverse order of their start, and then the network. It removes all that it
/// can, and then raises the first error. After a failed removal, a second call tries again; after a stop
/// that removed all, a second call does nothing.
pub async fn ContainerGroup::stop(self : ContainerGroup) -> Unit {
  if self.stopped {
    return
  }
  self.closed = true
  let mut first_error : Error? = None
  for container in self.containers.rev_iter() {
    container.stop() catch {
      error => if first_error is None { first_error = Some(error) }
    }
  }
  self.network.remove() catch {
    error => if first_error is None { first_error = Some(error) }
  }
  if first_error is Some(error) {
    raise error
  }
  self.stopped = true
}

///|
/// Whether the group was stopped.
pub fn ContainerGroup::is_stopped(self : ContainerGroup) -> Bool {
  self.stopped
}

///|
/// Creates a group, runs `body` with it, and stops the group when `body` returns, raises an error or is
/// cancelled.
pub async fn[X] with_container_group(
  session : Session,
  body : async (ContainerGroup) -> X,
) -> X {
  let group = ContainerGroup::create(session)
  defer @async.protect_from_cancel(() => group.stop() catch { _ => () })
  body(group)
}
