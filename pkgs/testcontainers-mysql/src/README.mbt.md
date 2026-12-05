# moonrockz/testcontainers-mysql

MySQL module for Testcontainers for MoonBit. It starts a MySQL server for a test and gives its connection
details.

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers-mysql` | `MysqlRequest`, `MysqlConnection` | all four |
| `moonrockz/testcontainers-mysql/runtime` | `run`, `with_mysql`, `MysqlContainer` | native |

## Defaults

| Setting | Default |
| --- | --- |
| Image | `mysql:8.4.13` |
| Database | `test` |
| User | `test` |
| Password | `test` (also the root password) |
| Port | `3306/tcp` |

When the user is `root`, the module sets only the root password. The container is ready when the user runs
`SELECT 1` over TCP inside the container and the mapped port accepts connections. During init, the image
runs a temporary server without TCP, so the check passes only on the final server, after the init scripts.

## Use

```mbt check
///|
test "a request for the root user" {
  let request = @mysql.MysqlRequest()
    .with_user(@tc.DatabaseUser("root"))
    .with_password(@tc.DatabasePassword("secret"))
  assert_eq(request.environment(), [
    ("MYSQL_DATABASE", "test"),
    ("MYSQL_ROOT_PASSWORD", "secret"),
  ])

  let connection : @mysql.MysqlConnection = {
    host: "localhost",
    port: 49153,
    database: "test",
    user: "test",
    password: "test",
  }
  inspect(connection.url(), content="mysql://test:test@localhost:49153/test")
}
```

On native, `with_mysql` starts the container and removes it when the body ends:

```moonbit nocheck
///|
async test "orders repository" {
  @runtime.with_session(session => {
    @mysql_runtime.with_mysql(session, @mysql.MysqlRequest(), mysql => {
      let url = mysql.connection_url() // mysql://test:test@localhost:49153/test
      ...
    })
  })
}
```

The database name, the user and the password are `@tc.DatabaseName`, `@tc.DatabaseUser` and
`@tc.DatabasePassword` values, which are not empty; an empty value raises `@tc.DatabaseSettingError`. Init scripts run in the database, in
the order that they are added.
