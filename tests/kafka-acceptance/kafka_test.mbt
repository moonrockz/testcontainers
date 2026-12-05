///|
/// Runs `body` in a session, or skips when no Docker Engine answers.
async fn in_session(
  name : String,
  body : async (@runtime.Session) -> Unit,
) -> Unit {
  @docker.with_docker(name, client => {
    let session = @runtime.Session::open(client)
    defer @async.protect_from_cancel(() => session.close() catch { _ => () })
    body(session)
  })
}

///|
async test "README names the default image" {
  for
    path in [
      "../pkgs/testcontainers-kafka/README.mbt.md", "../pkgs/testcontainers-kafka/src/README.mbt.md",
    ] {
    let file = @fs.open(path, mode=ReadOnly)
    defer file.close()
    let readme = @utf8.decode_lossy(file.read_all())
    assert_eq(
      @support.readme_image_mismatch(readme, @kafka.default_image),
      None,
      msg=path,
    )
  } // The package README, which `mbt check` compiles, and the module README must stay the same.
  let module_readme = @fs.open(
    "../pkgs/testcontainers-kafka/README.mbt.md",
    mode=ReadOnly,
  )
  defer module_readme.close()
  let package_readme = @fs.open(
    "../pkgs/testcontainers-kafka/src/README.mbt.md",
    mode=ReadOnly,
  )
  defer package_readme.close()
  assert_true(module_readme.read_all() == package_readme.read_all())
}

///|
/// Runs a Kafka command line tool in the container through `sh -c`.
async fn kafka_tool(
  container : @runtime.Container,
  script : String,
) -> @runtime.ExecResult {
  container.exec(@tc.CommandLine(["sh", "-c", script]))
}

///|
async test "Default request" {
  in_session("Default request", session => {
    @kafka_runtime.with_kafka(session, @kafka.KafkaRequest(), kafka => {
      let result = kafka_tool(
        kafka.container(),
        "/opt/kafka/bin/kafka-topics.sh --bootstrap-server $(hostname):9093 --create --topic t1",
      )
      assert_eq(result.exit_code, 0, msg=result.stderr)
    })
  })
}

///|
async test "Advertised address" {
  in_session("Advertised address", session => {
    @kafka_runtime.with_kafka(session, @kafka.KafkaRequest(), kafka => {
      let container = kafka.container()
      let expected = "\{container.host()}:\{container.mapped_port(@tc.ExposedPort(9092))}"
      assert_eq(kafka.bootstrap_servers(), expected)
      let result = kafka_tool(
        container, "/opt/kafka/bin/kafka-configs.sh --bootstrap-server $(hostname):9093 --describe --entity-type brokers --entity-name 1 --all",
      )
      assert_eq(result.exit_code, 0, msg=result.stderr)
      assert_true(
        result.stdout.contains("PLAINTEXT://\{expected}"),
        msg=result.stdout,
      )
    })
  })
}

///|
async test "Other container" {
  in_session("Other container", session => {
    @runtime.with_network(session, network => {
      let request = @kafka.KafkaRequest().with_network(
        network.name(),
        @tc.NetworkAlias("kafka"),
      )
      @kafka_runtime.with_kafka(session, request, kafka => {
        assert_eq(
          kafka.connection().network_bootstrap_servers,
          Some("kafka:9093"),
        )
        let client = @tc.ContainerRequest::from_image(@kafka.default_image)
          .with_command(@tc.CommandLine(["sleep", "120"]))
          .with_network(network.name())
        @runtime.with_container(session, client, other => {
          let result = kafka_tool(
            other, "/opt/kafka/bin/kafka-topics.sh --bootstrap-server kafka:9093 --create --topic from-network",
          )
          assert_eq(result.exit_code, 0, msg=result.stderr)
        })
      })
    })
  })
}
