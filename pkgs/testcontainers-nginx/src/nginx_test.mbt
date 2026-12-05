///|
test "web path rules" {
  assert_eq(@nginx.WebPath("data/items.json").to_string(), "data/items.json")
  for bad in ["", "/etc/passwd", "../etc/passwd", "a//b", "./a", "a/.."] {
    let result : Result[@nginx.WebPath, @nginx.WebPathError] = Ok(
      @nginx.WebPath(bad),
    ) catch {
      e => Err(e)
    }
    assert_eq(result, Err(InvalidWebPath(bad)), msg=bad)
  }
}

///|
test "content and configuration files" {
  let request = @nginx.NginxRequest()
    .with_text_file("data/items.json", "[]")
    .with_text_file("data/items.json", "[1]")
    .with_config("server { listen 80; }")
    .to_container_request()
  assert_eq(request.files().to_owned().map(f => f.path().to_string()), [
    "/usr/share/nginx/html/data/items.json", "/etc/nginx/conf.d/default.conf",
  ])
  assert_eq(request.files()[0].content(), b"[1]")
  assert_eq(request.exposed_ports().to_owned().map(p => p.to_string()), [
    "80/tcp",
  ])
}

///|
test "base URL" {
  let connection : @nginx.NginxConnection = { host: "localhost", port: 49400, }
  assert_eq(connection.base_url(), "http://localhost:49400")
}
