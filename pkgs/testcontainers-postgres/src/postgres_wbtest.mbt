///|
test "defaults" {
  let request = PostgresRequest()
  assert_eq(request.image().to_string(), default_image)
  assert_eq(request.database().to_string(), "test")
  assert_eq(request.user().to_string(), "test")
  assert_eq(request.password().to_string(), "test")
  let container = request.to_container_request()
  assert_eq(container.exposed_ports().to_owned().map(p => p.to_string()), [
    "5432/tcp",
  ])
  let env = container.env().to_owned().map(e => "\{e.0.to_string()}=\{e.1}")
  assert_eq(env, [
    "POSTGRES_DB=test", "POSTGRES_USER=test", "POSTGRES_PASSWORD=test",
  ])
  guard container.wait() is Some(wait) else { fail("no wait strategy") }
  assert_eq(wait.checks().map(c => c.describe()), [
    "command \"pg_isready -h 127.0.0.1 -U test -d test\"", "listening port 5432/tcp",
  ])
}

///|
test "typed settings" {
  // The setters take values that are not empty; `@tc.DatabaseName("")` and the others raise.
  let request = PostgresRequest()
    .with_database(@tc.DatabaseName("items"))
    .with_user(@tc.DatabaseUser("app"))
    .with_password(@tc.DatabasePassword("secret"))
  assert_eq(request.database().to_string(), "items")
  assert_eq(request.user().to_string(), "app")
  assert_eq(request.password().to_string(), "secret")
}

///|
test "init scripts keep their order" {
  let request = PostgresRequest()
    .with_init_script("CREATE TABLE a (id int);")
    .with_init_script("CREATE TABLE b (id int);")
    .to_container_request()
  let paths = request.files().to_owned().map(f => f.path().to_string())
  assert_eq(paths, [
    "/docker-entrypoint-initdb.d/001-init.sql", "/docker-entrypoint-initdb.d/002-init.sql",
  ])
  assert_eq(init_script_name(41), "042-init.sql")
}

///|
test "connection URL with special characters" {
  let connection = {
    host: "localhost",
    port: 55021,
    database: "test",
    user: "test",
    password: "p@ss/word",
  }
  assert_eq(
    connection.url(),
    "postgres://test:p%40ss%2Fword@localhost:55021/test",
  )
}
