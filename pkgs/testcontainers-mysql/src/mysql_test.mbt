///|
test "defaults" {
  let request = @mysql.MysqlRequest()
  assert_eq(request.image().to_string(), @mysql.default_image)
  assert_eq(request.environment(), [
    ("MYSQL_DATABASE", "test"),
    ("MYSQL_USER", "test"),
    ("MYSQL_PASSWORD", "test"),
    ("MYSQL_ROOT_PASSWORD", "test"),
  ])
  let container = request.to_container_request()
  assert_eq(container.exposed_ports().to_owned().map(p => p.to_string()), [
    "3306/tcp",
  ])
  guard container.wait() is Some(wait) else { fail("no wait strategy") }
  assert_eq(wait.checks().length(), 2)
}

///|
test "root user sets only the root password" {
  let request = @mysql.MysqlRequest().with_user("root").with_password("secret")
  assert_eq(request.environment(), [
    ("MYSQL_DATABASE", "test"),
    ("MYSQL_ROOT_PASSWORD", "secret"),
  ])
}

///|
test "empty settings" {
  let results : Array[Result[@mysql.MysqlRequest, @mysql.MysqlSettingError]] = [
    Ok(@mysql.MysqlRequest().with_database("")) catch {
      e => Err(e)
    },
    Ok(@mysql.MysqlRequest().with_user("")) catch {
      e => Err(e)
    },
    Ok(@mysql.MysqlRequest().with_password("")) catch {
      e => Err(e)
    },
  ]
  assert_true(results[0] is Err(EmptyDatabase))
  assert_true(results[1] is Err(EmptyUser))
  assert_true(results[2] is Err(EmptyPassword))
}

///|
test "init scripts keep their order" {
  let request = @mysql.MysqlRequest()
    .with_init_script("CREATE TABLE a (id int);")
    .with_init_script("CREATE TABLE b (id int);")
    .to_container_request()
  assert_eq(request.files().to_owned().map(f => f.path().to_string()), [
    "/docker-entrypoint-initdb.d/001-init.sql", "/docker-entrypoint-initdb.d/002-init.sql",
  ])
}

///|
test "connection URL" {
  let connection : @mysql.MysqlConnection = {
    host: "localhost",
    port: 49153,
    database: "test",
    user: "test",
    password: "test",
  }
  assert_eq(connection.url(), "mysql://test:test@localhost:49153/test")
}
