///|
test "owned settings are refused" {
  for name in @kafka.reserved_settings {
    let result : Result[@kafka.KafkaRequest, @kafka.KafkaSettingError] = Ok(
      @kafka.KafkaRequest().with_setting(name, "x"),
    ) catch {
      e => Err(e)
    }
    assert_eq(result, Err(ReservedSetting(name)))
  }
  let other : Result[@kafka.KafkaRequest, @kafka.KafkaSettingError] = Ok(
    @kafka.KafkaRequest().with_setting("JAVA_OPTS", "x"),
  ) catch {
    e => Err(e)
  }
  assert_eq(other, Err(NotKafkaSetting("JAVA_OPTS")))
}

///|
test "settings go into the environment" {
  let request = @kafka.KafkaRequest()
    .with_setting("KAFKA_NUM_PARTITIONS", "1")
    .with_setting("KAFKA_NUM_PARTITIONS", "3")
  assert_eq(request.settings().to_owned(), [("KAFKA_NUM_PARTITIONS", "3")])
  let container = request.to_container_request()
  assert_eq(container.env_value(@tc.EnvName("KAFKA_NUM_PARTITIONS")), Some("3"))
  assert_eq(
    container.env_value(@tc.EnvName("KAFKA_PROCESS_ROLES")),
    Some("broker,controller"),
  )
  assert_eq(container.exposed_ports()[0].to_string(), "9092/tcp")
  guard container.command() is Some(command) else { fail("no command") }
  assert_eq(command.arguments(), ["sh", "-c", @kafka.wait_for_script_command])
}

///|
test "starter script and advertised listeners" {
  let network_alias = @tc.NetworkAlias("kafka")
  assert_eq(
    @kafka.advertised_listeners("localhost", 49200, Some(network_alias)),
    "PLAINTEXT://localhost:49200,BROKER://kafka:9093",
  )
  assert_eq(
    @kafka.advertised_listeners("localhost", 49200, None),
    "PLAINTEXT://localhost:49200,BROKER://$(hostname):9093",
  )
  let script = @kafka.start_script("localhost", 49200, None)
  assert_true(script.contains("exec /etc/kafka/docker/run"))
}

///|
test "bootstrap servers" {
  let network_alias = @tc.NetworkAlias("kafka")
  let connection = @kafka.KafkaConnection::for_node(
    "localhost",
    49200,
    Some(network_alias),
  )
  assert_eq(connection.bootstrap_servers, "localhost:49200")
  assert_eq(connection.network_bootstrap_servers, Some("kafka:9093"))
  let alone = @kafka.KafkaConnection::for_node("localhost", 49200, None)
  assert_eq(alone.network_bootstrap_servers, None)
}
