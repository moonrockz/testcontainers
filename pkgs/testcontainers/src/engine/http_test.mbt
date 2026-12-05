///|
let ping_response : Bytes = b"HTTP/1.1 200 OK\r\nApi-Version: 1.54\r\nContent-Type: text/plain; charset=utf-8\r\nTransfer-Encoding: chunked\r\n\r\n2\r\nOK\r\n0\r\n\r\n"

///|
let created_response : Bytes = b"HTTP/1.1 201 Created\r\nContent-Type: application/json\r\nContent-Length: 15\r\n\r\n{\"Id\":\"abc123\"}"

///|
fn complete(data : Bytes, at_eof~ : Bool = false) -> @engine.HttpResponse raise {
  match @engine.decode_response(data, at_eof~) {
    Complete(response, ..) => response
    NeedMore => fail("expected a complete response")
  }
}

///|
test "chunked body" {
  let response = complete(ping_response)
  assert_eq(response.status(), 200)
  assert_eq(response.text(), "OK")
  assert_eq(response.header("api-version"), Some("1.54"))
}

///|
test "content-length body" {
  let response = complete(created_response)
  assert_eq(response.status(), 201)
  assert_eq(response.text(), "{\"Id\":\"abc123\"}")
}

///|
test "split reads at each byte position" {
  for full in [ping_response, created_response] {
    for split in 0..<full.length() {
      let prefix = full[:split]
      let result = @engine.decode_response(prefix)
      assert_true(result is NeedMore, msg="prefix of \{split} bytes")
    }
    guard @engine.decode_response(full) is Complete(_, consumed~) else {
      fail("full response")
    }
    assert_eq(consumed, full.length())
  }
}

///|
test "truncated response at end of stream" {
  let prefix = created_response[:created_response.length() - 3]
  let result : Result[_, @engine.HttpDecodeError] = Ok(
    @engine.decode_response(prefix, at_eof=true),
  ) catch {
    e => Err(e)
  }
  assert_true(result is Err(TruncatedResponse))
}

///|
test "body without length ends at end of stream" {
  let data = b"HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n\r\n{\"status\":\"x\"}\n"
  assert_true(@engine.decode_response(data) is NeedMore)
  assert_eq(complete(data, at_eof=true).text(), "{\"status\":\"x\"}\n")
}

///|
test "no content and informational responses" {
  let no_content = complete(
    b"HTTP/1.1 204 No Content\r\nServer: Docker\r\n\r\n",
  )
  assert_eq(no_content.status(), 204)
  assert_eq(no_content.body().length(), 0)
  let with_continue = complete(
    b"HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nhi",
  )
  assert_eq(with_continue.status(), 200)
  assert_eq(with_continue.text(), "hi")
}

///|
test "chunk extensions and trailers" {
  let data = b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n3;x=1\r\nabc\r\n2\r\nde\r\n0\r\nX-Trailer: 1\r\n\r\n"
  assert_eq(complete(data).text(), "abcde")
}

///|
test "malformed responses" {
  let bad_status : Result[_, @engine.HttpDecodeError] = Ok(
    @engine.decode_response(b"HTTX 200\r\n\r\n"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_status is Err(MalformedStatusLine(_)))
  let bad_chunk : Result[_, @engine.HttpDecodeError] = Ok(
    @engine.decode_response(
      b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\n",
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_chunk is Err(MalformedChunk(_)))
  let bad_header : Result[_, @engine.HttpDecodeError] = Ok(
    @engine.decode_response(b"HTTP/1.1 200 OK\r\nNoColon\r\n\r\n"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_header is Err(MalformedHeader("NoColon")))
}

///|
test "encode a request with a body" {
  let bytes = @engine.encode_request(
    Post,
    "/v1.44/containers/create",
    headers=[("Content-Type", "application/json")],
    body=b"{}",
  )
  let text = @utf8.decode_lossy(bytes)
  assert_true(text.has_prefix("POST /v1.44/containers/create HTTP/1.1\r\n"))
  assert_true(text.contains("Host: docker\r\n"))
  assert_true(text.contains("Connection: close\r\n"))
  assert_true(text.contains("Content-Length: 2\r\n"))
  assert_true(text.has_suffix("\r\n\r\n{}"))
}

///|
test "a POST without a body sends a zero length" {
  let text = @utf8.decode_lossy(
    @engine.encode_request(Post, "/v1.44/containers/x/start"),
  )
  assert_true(text.contains("Content-Length: 0\r\n"))
  let get = @utf8.decode_lossy(@engine.encode_request(Get, "/v1.44/_ping"))
  assert_false(get.contains("Content-Length"))
}

///|
test "repeated headers keep their order" {
  let response = complete(
    b"HTTP/1.1 200 OK\r\nSet-Cookie: oa_session=s1; Path=/; HttpOnly\r\nSet-Cookie: oa_csrf=c1; Path=/\r\nContent-Length: 0\r\n\r\n",
  )
  let cookies = response
    .headers()
    .iter()
    .filter(h => h.0.to_lower() == "set-cookie")
    .map(h => h.1)
    .collect()
  assert_eq(cookies, ["oa_session=s1; Path=/; HttpOnly", "oa_csrf=c1; Path=/"])
  assert_eq(
    response.header("set-cookie"),
    Some("oa_session=s1; Path=/; HttpOnly"),
  )
}

///|
test "extra request headers follow the fixed headers" {
  let request = @utf8.decode_lossy(
    @engine.encode_request(Get, "/api", host="localhost:80", headers=[
      ("Cookie", "a=1"),
      ("X-CSRF-Token", "t"),
    ]),
  )
  assert_eq(
    request, "GET /api HTTP/1.1\r\nHost: localhost:80\r\nUser-Agent: testcontainers-moonbit\r\nConnection: close\r\nCookie: a=1\r\nX-CSRF-Token: t\r\n\r\n",
  )
}

///|
test "a HEAD response has no body" {
  let data = b"HTTP/1.1 200 OK\r\nContent-Length: 1234\r\n\r\n"
  guard @engine.decode_response(data, head_request=true)
    is Complete(response, consumed~) else {
    fail("expected a complete response")
  }
  assert_eq(response.status(), 200)
  assert_eq(response.body().length(), 0)
  assert_eq(consumed, data.length())
  // Without the flag, the same bytes wait for the body.
  assert_true(@engine.decode_response(data) is NeedMore)
}
