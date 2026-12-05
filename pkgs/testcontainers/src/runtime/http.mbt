///|
/// Sends one HTTP/1.1 request to `host:port` and gives the response. Tests use it to reach a service in a
/// container through its mapped port; it is not a general HTTP client (no TLS, no redirects).
pub async fn http_request(
  host : String,
  port : Int32,
  verb : @engine.HttpMethod,
  target : String,
  body? : Bytes,
  content_type? : String,
) -> @engine.HttpResponse {
  let authority = if host.contains(":") {
    "[\{host}]:\{port}"
  } else {
    "\{host}:\{port}"
  }
  exchange(
    tcp_endpoint(host, port),
    { verb, target, body, content_type, },
    host_header=authority,
  )
}

///|
/// Sends a GET request for `target` to `host:port`.
pub async fn http_get(
  host : String,
  port : Int32,
  target : String,
) -> @engine.HttpResponse {
  http_request(host, port, Get, target)
}
