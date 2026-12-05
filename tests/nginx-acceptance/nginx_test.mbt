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
      "../pkgs/testcontainers-nginx/README.mbt.md", "../pkgs/testcontainers-nginx/src/README.mbt.md",
    ] {
    let file = @fs.open(path, mode=ReadOnly)
    defer file.close()
    let readme = @utf8.decode_lossy(file.read_all())
    assert_eq(
      @support.readme_image_mismatch(readme, @nginx.default_image),
      None,
      msg=path,
    )
  } // The package README, which `mbt check` compiles, and the module README must stay the same.
  let module_readme = @fs.open(
    "../pkgs/testcontainers-nginx/README.mbt.md",
    mode=ReadOnly,
  )
  defer module_readme.close()
  let package_readme = @fs.open(
    "../pkgs/testcontainers-nginx/src/README.mbt.md",
    mode=ReadOnly,
  )
  defer package_readme.close()
  assert_true(module_readme.read_all() == package_readme.read_all())
}

///|
async test "Default page" {
  in_session("Default page", session => {
    @nginx_runtime.with_nginx(session, @nginx.NginxRequest(), nginx => {
      let connection = nginx.connection()
      let response = @runtime.http_get(connection.host, connection.port, "/")
      assert_eq(response.status(), 200)
      assert_eq(
        nginx.base_url(),
        "http://\{connection.host}:\{connection.port}",
      )
    })
  })
}

///|
async test "Serve a file" {
  in_session("Serve a file", session => {
    let request = @nginx.NginxRequest().with_text_file("data/items.json", "[]")
    @nginx_runtime.with_nginx(session, request, nginx => {
      let connection = nginx.connection()
      let response = @runtime.http_get(
        connection.host,
        connection.port,
        "/data/items.json",
      )
      assert_eq(response.status(), 200)
      assert_eq(response.text(), "[]")
    })
  })
}

///|
let health_config : String =
  #|server {
  #|  listen 80;
  #|  location = /health { return 204; }
  #|  location / { root /usr/share/nginx/html; }
  #|}

///|
async test "Custom configuration" {
  in_session("Custom configuration", session => {
    let request = @nginx.NginxRequest().with_config(health_config)
    @nginx_runtime.with_nginx(session, request, nginx => {
      let connection = nginx.connection()
      let response = @runtime.http_get(
        connection.host,
        connection.port,
        "/health",
      )
      assert_eq(response.status(), 204)
    })
  })
}
