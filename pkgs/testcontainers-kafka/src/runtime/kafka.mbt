///|
/// A running Kafka node and its bootstrap servers.
pub struct KafkaContainer {
  container : @tc_runtime.Container
  connection : @kafka.KafkaConnection
}

///|
/// The running container, for exec, logs and file copy.
pub fn KafkaContainer::container(
  self : KafkaContainer,
) -> @tc_runtime.Container {
  self.container
}

///|
/// The bootstrap servers for the test host and for the network.
pub fn KafkaContainer::connection(
  self : KafkaContainer,
) -> @kafka.KafkaConnection {
  self.connection
}

///|
/// `<container host>:<mapped port of 9092/tcp>`, for clients on the test host.
pub fn KafkaContainer::bootstrap_servers(self : KafkaContainer) -> String {
  self.connection.bootstrap_servers
}

///|
/// Starts a Kafka node in `session`. After start, it writes the starter script with the advertised
/// listeners, because the mapped port is known only then.
pub async fn run(
  session : @tc_runtime.Session,
  request : @kafka.KafkaRequest,
) -> KafkaContainer {
  let port = @tc.ExposedPort(@kafka.host_listener_port)
  let network_alias = request.network_alias()
  let write_script = async fn(container : @tc_runtime.Container) {
    let script = @kafka.start_script(
      container.host(),
      container.mapped_port(port),
      network_alias,
    )
    container.copy_file(
      @tc.ContainerFile(
        @tc.ContainerPath(@kafka.start_script_path),
        @utf8.encode(script),
        mode=@tc.FileMode::executable(),
      ),
    )
  }
  let container = @tc_runtime.Container::start(
    session,
    request.to_container_request(),
    after_start=write_script,
  )
  let connection = @kafka.KafkaConnection::for_node(
    container.host(),
    container.mapped_port(port),
    network_alias,
  )
  { container, connection, }
}

///|
/// Starts a Kafka node, runs `body` with it, and removes it when `body` returns, raises an error or is
/// cancelled.
pub async fn[X] with_kafka(
  session : @tc_runtime.Session,
  request : @kafka.KafkaRequest,
  body : async (KafkaContainer) -> X,
) -> X {
  let kafka = run(session, request)
  defer @async.protect_from_cancel(() => {
    kafka.container.stop() catch {
      _ => ()
    }
  })
  body(kafka)
}
