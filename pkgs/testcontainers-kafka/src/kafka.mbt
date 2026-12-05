///|
/// The image that the module starts by default. The README names the same tag.
pub let default_image : String = "apache/kafka:4.4.0"

///|
/// The listener for clients on the test host. The broker advertises the mapped port.
pub let host_listener_port : Int32 = 9092

///|
/// The listener for brokers and for other containers on a network.
pub let network_listener_port : Int32 = 9093

///|
/// The controller listener.
pub let controller_port : Int32 = 9094

///|
/// The path of the starter script that the module writes after start.
pub let start_script_path : String = "/tc-start.sh"

///|
/// The command of the container: it waits for the starter script and then runs it.
pub let wait_for_script_command : String = "while [ ! -f /tc-start.sh ]; do sleep 0.1; done; exec sh /tc-start.sh"

///|
/// The log line of a started broker.
pub let started_log_line : String = "Kafka Server started"

///|
/// The settings that the module owns.
pub let reserved_settings : Array[String] = [
  "KAFKA_LISTENERS", "KAFKA_ADVERTISED_LISTENERS", "KAFKA_PROCESS_ROLES", "KAFKA_NODE_ID",
  "KAFKA_CONTROLLER_QUORUM_VOTERS", "KAFKA_LISTENER_SECURITY_PROTOCOL_MAP", "KAFKA_CONTROLLER_LISTENER_NAMES",
  "KAFKA_INTER_BROKER_LISTENER_NAME",
]

///|
/// Raised when a broker setting cannot be used.
#derive(Eq, Debug)
pub(all) suberror KafkaSettingError {
  /// The name does not start with `KAFKA_`, or is not a valid environment variable name.
  NotKafkaSetting(String)
  /// The module owns the setting: the listeners, the advertised listeners or the node role.
  ReservedSetting(String)
}

///|
/// A request for one Kafka node that is broker and controller in KRaft mode.
#derive(Eq, Debug)
struct KafkaRequest {
  image : @tc.ImageReference
  settings : Array[(String, String)]
  network : (@tc.NetworkName, @tc.NetworkAlias)?
}

///|
/// The default Kafka request.
pub fn KafkaRequest::KafkaRequest() -> KafkaRequest {
  {
    image: @tc.ImageReference(default_image) catch {
      _ => panic()
    },
    settings: [],
    network: None,
  }
}

///|
pub fn KafkaRequest::with_image(
  self : KafkaRequest,
  image : @tc.ImageReference,
) -> KafkaRequest {
  { ..self, image, }
}

///|
/// Adds a broker setting, such as `KAFKA_NUM_PARTITIONS`. A second value for the same name replaces the
/// first.
pub fn KafkaRequest::with_setting(
  self : KafkaRequest,
  name : String,
  value : String,
) -> KafkaRequest raise KafkaSettingError {
  if !name.has_prefix("KAFKA_") ||
    (try {
      let _ = @tc.EnvName(name)
      false
    } catch {
      _ => true
    }) {
    raise NotKafkaSetting(name)
  }
  if reserved_settings.contains(name) {
    raise ReservedSetting(name)
  }
  let settings = self.settings.filter(s => s.0 != name)
  settings.push((name, value))
  { ..self, settings, }
}

///|
/// Attaches the container to `network`, where the broker advertises `<network_alias>:9093`.
pub fn KafkaRequest::with_network(
  self : KafkaRequest,
  network : @tc.NetworkName,
  network_alias : @tc.NetworkAlias,
) -> KafkaRequest {
  { ..self, network: Some((network, network_alias)), }
}

///|
pub fn KafkaRequest::image(self : KafkaRequest) -> @tc.ImageReference {
  self.image
}

///|
pub fn KafkaRequest::settings(
  self : KafkaRequest,
) -> ArrayView[(String, String)] {
  self.settings
}

///|
/// The network network_alias, if the request attaches to a network.
pub fn KafkaRequest::network_alias(self : KafkaRequest) -> @tc.NetworkAlias? {
  self.network.map(n => n.1)
}

///|
/// The settings of a single node in KRaft mode, with the three listeners.
pub fn node_settings() -> Array[(String, String)] {
  [
    ("KAFKA_NODE_ID", "1"),
    ("KAFKA_PROCESS_ROLES", "broker,controller"),
    (
      "KAFKA_LISTENERS",
      "PLAINTEXT://0.0.0.0:\{host_listener_port},BROKER://0.0.0.0:\{network_listener_port},CONTROLLER://0.0.0.0:\{controller_port}",
    ),
    (
      "KAFKA_LISTENER_SECURITY_PROTOCOL_MAP", "PLAINTEXT:PLAINTEXT,BROKER:PLAINTEXT,CONTROLLER:PLAINTEXT",
    ),
    ("KAFKA_CONTROLLER_QUORUM_VOTERS", "1@localhost:\{controller_port}"),
    ("KAFKA_CONTROLLER_LISTENER_NAMES", "CONTROLLER"),
    ("KAFKA_INTER_BROKER_LISTENER_NAME", "BROKER"),
    ("KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR", "1"),
    ("KAFKA_TRANSACTION_STATE_LOG_REPLICATION_FACTOR", "1"),
    ("KAFKA_TRANSACTION_STATE_LOG_MIN_ISR", "1"),
    ("KAFKA_GROUP_INITIAL_REBALANCE_DELAY_MS", "0"),
  ]
}

///|
/// The container request. The command waits for the starter script, which the runtime writes after start
/// when the mapped port is known. The container is ready when the broker logs that it started.
pub fn KafkaRequest::to_container_request(
  self : KafkaRequest,
) -> @tc.ContainerRequest raise {
  let mut request = @tc.ContainerRequest(self.image)
    .with_exposed_port(@tc.ExposedPort(host_listener_port))
    .with_command(@tc.CommandLine(["sh", "-c", wait_for_script_command]))
  for setting in node_settings() {
    request = request.with_env_text(setting.0, setting.1)
  }
  for setting in self.settings {
    request = request.with_env_text(setting.0, setting.1)
  }
  if self.network is Some((network, network_alias)) {
    request = request.with_network(network, aliases=[network_alias])
  }
  request.with_wait(@tc.WaitStrategy::log_message(started_log_line))
}

///|
/// The advertised listeners: the container host and the mapped port for the test host, and the network
/// network_alias, or the container host name, for other containers.
pub fn advertised_listeners(
  host : String,
  mapped_port : Int32,
  network_alias : @tc.NetworkAlias?,
) -> String {
  let host = if host.contains(":") { "[\{host}]" } else { host }
  let broker = match network_alias {
    Some(network_alias) => network_alias.to_string()
    None => "$(hostname)"
  }
  "PLAINTEXT://\{host}:\{mapped_port},BROKER://\{broker}:\{network_listener_port}"
}

///|
/// The starter script: it sets the advertised listeners and runs the start command of the image.
pub fn start_script(
  host : String,
  mapped_port : Int32,
  network_alias : @tc.NetworkAlias?,
) -> String {
  let listeners = advertised_listeners(host, mapped_port, network_alias)
  "#!/bin/sh\nexport KAFKA_ADVERTISED_LISTENERS=\"\{listeners}\"\nexec /etc/kafka/docker/run\n"
}

///|
/// The bootstrap servers of a running Kafka node.
#derive(Eq, Debug)
pub(all) struct KafkaConnection {
  /// `<container host>:<mapped port of 9092/tcp>`, for clients on the test host.
  bootstrap_servers : String
  /// `<network_alias>:9093`, for containers on the network of the request, or `None` without a network.
  network_bootstrap_servers : String?
}

///|
/// The connection for a node with `network_alias` on its network.
pub fn KafkaConnection::for_node(
  host : String,
  mapped_port : Int32,
  network_alias : @tc.NetworkAlias?,
) -> KafkaConnection {
  let host = if host.contains(":") { "[\{host}]" } else { host }
  {
    bootstrap_servers: "\{host}:\{mapped_port}",
    network_bootstrap_servers: network_alias.map(a => {
      "\{a}:\{network_listener_port}"
    }),
  }
}
