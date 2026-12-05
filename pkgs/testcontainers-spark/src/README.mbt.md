# moonrockz/testcontainers-spark

Apache Spark module for Testcontainers for MoonBit. It starts a Spark Connect server in local mode and
gives its Spark Connect URL and its Spark UI URL.

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers-spark` | `SparkRequest`, `SparkConfKey`, `SparkConnection` | all four |
| `moonrockz/testcontainers-spark/runtime` | `run`, `with_spark`, `SparkContainer` | native |

## Defaults

| Setting | Default |
| --- | --- |
| Image | `apache/spark:4.3.0` |
| Master | `local[*]` |
| Spark Connect port | `15002/tcp` |
| Spark UI port | `4040/tcp` |

The container runs `start-connect-server.sh` with `SPARK_NO_DAEMONIZE=1`, so the server stays in the
foreground. It is ready when the server logs `Spark Connect server started` and the mapped Spark Connect
port accepts connections.

`with_config` adds `--conf <key>=<value>` to the server command. A `SparkConfKey` must start with `spark.`,
else `SparkConfKey(...)` raises `InvalidConfigKey`.

## Use

```mbt check
///|
test "a Spark request with a configuration entry" {
  let request = @spark.SparkRequest().with_config(
    @spark.SparkConfKey("spark.sql.shuffle.partitions"),
    "4",
  )
  inspect(request.config().length(), content="1")
  let connection : @spark.SparkConnection = {
    host: "localhost",
    connect_port: 49500,
    ui_port: 49501,
  }
  inspect(connection.connect_url(), content="sc://localhost:49500")
  inspect(connection.ui_url(), content="http://localhost:49501")
}
```

On native, `with_spark` starts the server and removes it when the body ends:

```moonbit nocheck
///|
async test "report job" {
  @runtime.with_session(session => {
    @spark_runtime.with_spark(session, @spark.SparkRequest(), spark => {
      let url = spark.connect_url() // sc://localhost:49500
      ...
    })
  })
}
```
