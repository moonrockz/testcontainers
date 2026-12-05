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
/// Runs SQL with psql in the container and gives the result.
async fn psql(
  postgres : @postgres_runtime.PostgresContainer,
  sql : String,
) -> @runtime.ExecResult {
  let connection = postgres.connection()
  postgres
  .container()
  .exec(
    @tc.CommandLine([
      "psql",
      "-U",
      connection.user,
      "-d",
      connection.database,
      "-tAc",
      sql,
    ]),
  )
}

///|
async test "README names the default image" {
  for
    path in [
      "../pkgs/testcontainers-postgres/README.mbt.md", "../pkgs/testcontainers-postgres/src/README.mbt.md",
    ] {
    let file = @fs.open(path, mode=ReadOnly)
    defer file.close()
    let readme = @utf8.decode_lossy(file.read_all())
    assert_eq(
      @support.readme_image_mismatch(readme, @postgres.default_image),
      None,
      msg=path,
    )
  } // The package README, which `mbt check` compiles, and the module README must stay the same.
  let module_readme = @fs.open(
    "../pkgs/testcontainers-postgres/README.mbt.md",
    mode=ReadOnly,
  )
  defer module_readme.close()
  let package_readme = @fs.open(
    "../pkgs/testcontainers-postgres/src/README.mbt.md",
    mode=ReadOnly,
  )
  defer package_readme.close()
  assert_true(module_readme.read_all() == package_readme.read_all())
}

///|
async test "Default request" {
  in_session("Default request", session => {
    @postgres_runtime.with_postgres(session, @postgres.PostgresRequest(), postgres => {
      let result = psql(postgres, "SELECT 1")
      assert_eq(result.exit_code, 0, msg=result.stderr)
      assert_eq(result.stdout.trim(), "1")
      let connection = postgres.connection()
      assert_eq(connection.host, session.client().host())
      assert_eq(
        postgres.connection_url(),
        "postgres://test:test@\{connection.host}:\{connection.port}/test",
      )
    })
  })
}

///|
async test "Init script runs" {
  in_session("Init script runs", session => {
    let request = @postgres.PostgresRequest().with_init_script(
      "CREATE TABLE items (id int);",
    )
    @postgres_runtime.with_postgres(session, request, postgres => {
      let result = psql(postgres, "SELECT count(*) FROM items")
      assert_eq(result.exit_code, 0, msg=result.stderr)
      assert_eq(result.stdout.trim(), "0")
    })
  })
}

///|
async test "Ready after init" {
  in_session("Ready after init", session => {
    let request = @postgres.PostgresRequest()
      .with_init_script("SELECT pg_sleep(5);")
      .with_init_script("CREATE TABLE done (id int);")
    let started = @async.now()
    @postgres_runtime.with_postgres(session, request, postgres => {
      let elapsed = (@async.now() - started).to_int()
      assert_true(elapsed >= 5000, msg="ready after \{elapsed} ms")
      let result = psql(postgres, "SELECT count(*) FROM done")
      assert_eq(result.exit_code, 0, msg=result.stderr)
    })
  })
}

///|
async test "Password with special characters" {
  in_session("Password with special characters", session => {
    let request = @postgres.PostgresRequest().with_password(
      @tc.DatabasePassword("p@ss/word"),
    )
    @postgres_runtime.with_postgres(session, request, postgres => {
      let url = postgres.connection_url()
      assert_true(url.contains("p%40ss%2Fword"), msg=url)
      // The same encoded password works over TCP inside the container.
      let inside = "postgres://test:p%40ss%2Fword@127.0.0.1:5432/test"
      let result = postgres
        .container()
        .exec(@tc.CommandLine(["psql", inside, "-tAc", "SELECT 1"]))
      assert_eq(result.exit_code, 0, msg=result.stderr)
    })
  })
}
