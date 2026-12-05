# moonrockz/testcontainers-postgres

PostgreSQL module for Testcontainers for MoonBit. It starts a PostgreSQL server for a test and gives its
connection details.

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers-postgres` | `PostgresRequest`, `PostgresConnection` | all four |
| `moonrockz/testcontainers-postgres/runtime` | `run`, `with_postgres`, `PostgresContainer` | native |

## Defaults

| Setting | Default |
| --- | --- |
| Image | `postgres:18.7-alpine` |
| Database | `test` |
| User | `test` |
| Password | `test` |
| Port | `5432/tcp` |

The container is ready when `pg_isready -h 127.0.0.1` succeeds inside the container and the mapped port
accepts connections. During init, the image runs a temporary server without TCP, so the check passes only
on the final server, after the init scripts.

## Use

```mbt check
///|
test "a request with an init script" {
  let request = @postgres.PostgresRequest()
    .with_password(@tc.DatabasePassword("p@ss/word"))
    .with_init_script("CREATE TABLE items (id int);")
  inspect(request.init_scripts().length(), content="1")
  let connection : @postgres.PostgresConnection = {
    host: "localhost",
    port: 55021,
    database: request.database().to_string(),
    user: request.user().to_string(),
    password: request.password().to_string(),
  }
  inspect(
    connection.url(),
    content="postgres://test:p%40ss%2Fword@localhost:55021/test",
  )
}
```

On native, `with_postgres` starts the container and removes it when the body ends:

```moonbit nocheck
///|
async test "items repository" {
  @runtime.with_session(session => {
    @postgres_runtime.with_postgres(session, @postgres.PostgresRequest(), pg => {
      let url = pg.connection_url() // postgres://test:test@localhost:55021/test
      ...
    })
  })
}
```

The database name, the user and the password are `@tc.DatabaseName`, `@tc.DatabaseUser` and
`@tc.DatabasePassword` values, which are not empty; an empty value raises `@tc.DatabaseSettingError`. Init scripts run in the order that
they are added.
