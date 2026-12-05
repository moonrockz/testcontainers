///|
/// The image that the module starts by default. The README names the same tag.
pub let default_image : String = "apache/spark:4.3.0"

///|
/// The Spark Connect port in the container.
pub let connect_port : Int32 = 15002

///|
/// The Spark UI port in the container.
pub let ui_port : Int32 = 4040

///|
/// The script that starts the Spark Connect server.
pub let start_script : String = "/opt/spark/sbin/start-connect-server.sh"

///|
/// The log line of a started Spark Connect server.
pub let started_log_line : String = "Spark Connect server started"

///|
/// Raised when a configuration key is not a Spark configuration key.
#derive(Eq, Debug)
pub(all) suberror SparkConfigError {
  /// The key is empty or does not start with `spark.`.
  InvalidConfigKey(String)
}

///|
/// A Spark configuration key, such as `spark.sql.shuffle.partitions`.
#derive(Eq, Debug)
struct SparkConfKey {
  key : String
}

///|
/// A key that starts with `spark.` and has more after it.
pub fn SparkConfKey::SparkConfKey(
  key : String,
) -> SparkConfKey raise SparkConfigError {
  if !key.has_prefix("spark.") || key.length() == "spark.".length() {
    raise InvalidConfigKey(key)
  }
  { key, }
}

///|
pub fn SparkConfKey::to_string(self : SparkConfKey) -> String {
  self.key
}

///|
pub impl Show for SparkConfKey with fn output(self, logger) {
  logger.write_string(self.key)
}

///|
/// A request for a Spark Connect server in local mode.
#derive(Eq, Debug)
struct SparkRequest {
  image : @tc.ImageReference
  config : Array[(SparkConfKey, String)]
}

///|
/// The default Spark request.
pub fn SparkRequest::SparkRequest() -> SparkRequest {
  {
    image: @tc.ImageReference(default_image) catch {
      _ => panic()
    },
    config: [],
  }
}

///|
pub fn SparkRequest::with_image(
  self : SparkRequest,
  image : @tc.ImageReference,
) -> SparkRequest {
  { ..self, image, }
}

///|
/// Adds a configuration entry, such as `spark.sql.shuffle.partitions=4`. The server gets it as
/// `--conf <key>=<value>`. A second value for the same key replaces the first.
pub fn SparkRequest::with_config(
  self : SparkRequest,
  key : SparkConfKey,
  value : String,
) -> SparkRequest {
  let config = self.config.filter(c => c.0 != key)
  config.push((key, value))
  { ..self, config, }
}

///|
pub fn SparkRequest::image(self : SparkRequest) -> @tc.ImageReference {
  self.image
}

///|
pub fn SparkRequest::config(
  self : SparkRequest,
) -> ArrayView[(SparkConfKey, String)] {
  self.config
}

///|
/// The command of the server: the start script in local mode, with each configuration entry.
pub fn SparkRequest::command(self : SparkRequest) -> Array[String] {
  let arguments = [start_script, "--master", "local[*]"]
  for entry in self.config {
    arguments.push("--conf")
    arguments.push("\{entry.0.key}=\{entry.1}")
  }
  arguments
}

///|
/// The container request. `SPARK_NO_DAEMONIZE` keeps the server in the foreground. The container is ready
/// when the server logs that it started and `15002/tcp` accepts connections.
pub fn SparkRequest::to_container_request(
  self : SparkRequest,
) -> @tc.ContainerRequest raise {
  let connect = @tc.ExposedPort(connect_port)
  @tc.ContainerRequest(self.image)
  .with_exposed_port(connect)
  .with_exposed_port(@tc.ExposedPort(ui_port))
  .with_env_text("SPARK_NO_DAEMONIZE", "1")
  .with_command(@tc.CommandLine(self.command()))
  .with_wait(
    @tc.WaitStrategy::all_of([
      @tc.WaitStrategy::log_message(started_log_line),
      @tc.WaitStrategy::listening_port(connect),
    ]),
  )
}

///|
/// Where a running Spark Connect server is.
#derive(Eq, Debug)
pub(all) struct SparkConnection {
  host : String
  connect_port : Int32
  ui_port : Int32
}

///|
fn url_host(host : String) -> String {
  if host.contains(":") {
    "[\{host}]"
  } else {
    host
  }
}

///|
/// `sc://<host>:<mapped port of 15002>`.
pub fn SparkConnection::connect_url(self : SparkConnection) -> String {
  "sc://\{url_host(self.host)}:\{self.connect_port}"
}

///|
/// `http://<host>:<mapped port of 4040>`.
pub fn SparkConnection::ui_url(self : SparkConnection) -> String {
  "http://\{url_host(self.host)}:\{self.ui_port}"
}
