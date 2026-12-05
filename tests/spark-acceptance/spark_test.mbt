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
      "../pkgs/testcontainers-spark/README.mbt.md", "../pkgs/testcontainers-spark/src/README.mbt.md",
    ] {
    let file = @fs.open(path, mode=ReadOnly)
    defer file.close()
    let readme = @utf8.decode_lossy(file.read_all())
    assert_eq(
      @support.readme_image_mismatch(readme, @spark.default_image),
      None,
      msg=path,
    )
  } // The package README, which `mbt check` compiles, and the module README must stay the same.
  let module_readme = @fs.open(
    "../pkgs/testcontainers-spark/README.mbt.md",
    mode=ReadOnly,
  )
  defer module_readme.close()
  let package_readme = @fs.open(
    "../pkgs/testcontainers-spark/src/README.mbt.md",
    mode=ReadOnly,
  )
  defer package_readme.close()
  assert_true(module_readme.read_all() == package_readme.read_all())
}

///|
/// Reads a JSON document from the Spark UI REST API.
async fn ui_json(
  spark : @spark_runtime.SparkContainer,
  target : String,
) -> Json {
  let connection = spark.connection()
  let response = @runtime.http_get(connection.host, connection.ui_port, target)
  assert_eq(response.status(), 200, msg=target)
  @json.parse(response.text())
}

///|
/// The identifiers of the applications that have not completed.
fn running_applications(applications : Json) -> Array[String] {
  guard applications is Array(entries) else { return [] }
  let running = []
  for entry in entries {
    guard entry is { "id": String(id), "attempts": Array(attempts), .. } else {
      continue
    }
    if attempts.iter().any(a => a is { "completed": False, .. }) {
      running.push(id)
    }
  }
  running
}

///|
async test "Default request" {
  in_session("Default request", session => {
    @spark_runtime.with_spark(session, @spark.SparkRequest(), spark => {
      let applications = ui_json(spark, "/api/v1/applications")
      assert_eq(running_applications(applications).length(), 1)
      let connection = spark.connection()
      assert_eq(
        spark.connect_url(),
        "sc://\{connection.host}:\{connection.connect_port}",
      )
    })
  })
}

///|
async test "Configuration entry" {
  in_session("Configuration entry", session => {
    let request = @spark.SparkRequest().with_config(
      @spark.SparkConfKey("spark.sql.shuffle.partitions"),
      "4",
    )
    @spark_runtime.with_spark(session, request, spark => {
      let ids = running_applications(ui_json(spark, "/api/v1/applications"))
      let environment = ui_json(
        spark,
        "/api/v1/applications/\{ids[0]}/environment",
      )
      guard environment is { "sparkProperties": Array(properties), .. } else {
        fail("no sparkProperties")
      }
      let found = properties
        .iter()
        .find_first(p => {
          p is Array([String("spark.sql.shuffle.partitions"), String(_)])
        })
      assert_eq(
        found,
        Some(
          Json::array([
            Json::string("spark.sql.shuffle.partitions"),
            Json::string("4"),
          ]),
        ),
      )
    })
  })
}
