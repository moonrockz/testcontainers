///|
test "configuration keys" {
  for bad in ["", "sql.shuffle.partitions", "spark.", "Spark.sql.x"] {
    let result : Result[@spark.SparkConfKey, @spark.SparkConfigError] = Ok(
      @spark.SparkConfKey(bad),
    ) catch {
      e => Err(e)
    }
    assert_eq(result, Err(InvalidConfigKey(bad)), msg=bad)
  }
}

///|
test "configuration entries go to the command" {
  let request = @spark.SparkRequest()
    .with_config(@spark.SparkConfKey("spark.sql.shuffle.partitions"), "8")
    .with_config(@spark.SparkConfKey("spark.sql.shuffle.partitions"), "4")
  assert_eq(request.command(), [
    "/opt/spark/sbin/start-connect-server.sh", "--master", "local[*]", "--conf",
    "spark.sql.shuffle.partitions=4",
  ])
  let container = request.to_container_request()
  assert_eq(container.exposed_ports().to_owned().map(p => p.to_string()), [
    "15002/tcp", "4040/tcp",
  ])
  assert_eq(container.env_value(@tc.EnvName("SPARK_NO_DAEMONIZE")), Some("1"))
  assert_eq(container.effective_wait().unwrap().checks().length(), 2)
}

///|
test "connection URLs" {
  let connection : @spark.SparkConnection = {
    host: "localhost",
    connect_port: 49500,
    ui_port: 49501,
  }
  assert_eq(connection.connect_url(), "sc://localhost:49500")
  assert_eq(connection.ui_url(), "http://localhost:49501")
}
