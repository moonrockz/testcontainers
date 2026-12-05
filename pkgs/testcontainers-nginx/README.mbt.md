# moonrockz/testcontainers-nginx

NGINX module for Testcontainers for MoonBit. It starts an NGINX server that serves the files and the
configuration of a test.

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers-nginx` | `NginxRequest`, `WebPath`, `NginxConnection` | all four |
| `moonrockz/testcontainers-nginx/runtime` | `run`, `with_nginx`, `NginxContainer` | native |

## Defaults

| Setting | Default |
| --- | --- |
| Image | `nginx:1.29.8-alpine` |
| Port | `80/tcp` |

Content files go under `/usr/share/nginx/html` before start. A configuration replaces
`/etc/nginx/conf.d/default.conf`. The container is ready when an HTTP request to port 80 gives any
response.

A `WebPath` is relative to the web root and has no empty, `.` or `..` segment, so a file cannot go
outside the web root.

## Use

```mbt check
///|
test "serve a JSON file" {
  let request = @nginx.NginxRequest().with_text_file("data/items.json", "[]")
  inspect(request.files()[0].0, content="data/items.json")
  let outside : Result[@nginx.WebPath, @nginx.WebPathError] = Ok(
    @nginx.WebPath("../etc/passwd"),
  ) catch {
    e => Err(e)
  }
  assert_true(outside is Err(InvalidWebPath(_)))
  let connection : @nginx.NginxConnection = { host: "localhost", port: 49400, }
  inspect(connection.base_url(), content="http://localhost:49400")
}
```

On native, `with_nginx` starts the container and removes it when the body ends:

```moonbit nocheck
///|
async test "client reads items" {
  @runtime.with_session(session => {
    let request = @nginx.NginxRequest().with_text_file("data/items.json", "[]")
    @nginx_runtime.with_nginx(session, request, nginx => {
      let url = nginx.base_url() + "/data/items.json"
      ...
    })
  })
}
```
