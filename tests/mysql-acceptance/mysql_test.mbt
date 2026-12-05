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
/// Runs SQL with the mysql client over TCP inside the container.
async fn sql(
  mysql : @mysql_runtime.MysqlContainer,
  statement : String,
  database? : String,
) -> @runtime.ExecResult {
  let connection = mysql.connection()
  let arguments = [
    "mysql",
    "-h",
    "127.0.0.1",
    "-u",
    connection.user,
    "-p\{connection.password}",
    "-N",
    "-e",
    statement,
  ]
  if database is Some(name) {
    arguments.push(name)
  }
  mysql.container().exec(@tc.CommandLine(arguments))
}

///|
async test "README names the default image" {
  for
    path in [
      "../pkgs/testcontainers-mysql/README.mbt.md", "../pkgs/testcontainers-mysql/src/README.mbt.md",
    ] {
    let file = @fs.open(path, mode=ReadOnly)
    defer file.close()
    let readme = @utf8.decode_lossy(file.read_all())
    assert_eq(
      @support.readme_image_mismatch(readme, @mysql.default_image),
      None,
      msg=path,
    )
  } // The package README, which `mbt check` compiles, and the module README must stay the same.
  let module_readme = @fs.open(
    "../pkgs/testcontainers-mysql/README.mbt.md",
    mode=ReadOnly,
  )
  defer module_readme.close()
  let package_readme = @fs.open(
    "../pkgs/testcontainers-mysql/src/README.mbt.md",
    mode=ReadOnly,
  )
  defer package_readme.close()
  assert_true(module_readme.read_all() == package_readme.read_all())
}

///|
async test "Default request" {
  in_session("Default request", session => {
    @mysql_runtime.with_mysql(session, @mysql.MysqlRequest(), mysql => {
      let result = sql(mysql, "SELECT 1", database="test")
      assert_eq(result.exit_code, 0, msg=result.stderr)
      assert_eq(result.stdout.trim(), "1")
      let connection = mysql.connection()
      assert_eq(
        mysql.connection_url(),
        "mysql://test:test@\{connection.host}:\{connection.port}/test",
      )
    })
  })
}

///|
async test "Root user" {
  in_session("Root user", session => {
    let request = @mysql.MysqlRequest()
      .with_user(@tc.DatabaseUser("root"))
      .with_password(@tc.DatabasePassword("secret"))
    @mysql_runtime.with_mysql(session, request, mysql => {
      let result = mysql
        .container()
        .exec(
          @tc.CommandLine([
            "mysql", "-h", "127.0.0.1", "-u", "root", "-psecret", "-e", "SELECT 1",
          ]),
        )
      assert_eq(result.exit_code, 0, msg=result.stderr)
    })
  })
}

///|
async test "Init script runs" {
  in_session("Init script runs", session => {
    let request = @mysql.MysqlRequest().with_init_script(
      "CREATE TABLE items (id int);",
    )
    @mysql_runtime.with_mysql(session, request, mysql => {
      let result = sql(mysql, "SELECT count(*) FROM items", database="test")
      assert_eq(result.exit_code, 0, msg=result.stderr)
      assert_eq(result.stdout.trim(), "0")
    })
  })
}

///|
async test "Temporary server" {
  in_session("Temporary server", session => {
    // A slow init script keeps the temporary server, which has no TCP, running for 3 seconds.
    let request = @mysql.MysqlRequest()
      .with_init_script("DO SLEEP(3);")
      .with_init_script("CREATE TABLE done (id int);")
    @mysql_runtime.with_mysql(session, request, mysql => {
      let result = sql(mysql, "SELECT count(*) FROM done", database="test")
      assert_eq(result.exit_code, 0, msg=result.stderr)
    })
  })
}
