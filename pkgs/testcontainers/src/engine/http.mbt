///|
/// An HTTP request verb.
#derive(Eq, Debug)
pub(all) enum HttpMethod {
  Get
  Post
  Put
  Delete
  Head
}

///|
pub fn HttpMethod::to_string(self : HttpMethod) -> String {
  match self {
    Get => "GET"
    Post => "POST"
    Put => "PUT"
    Delete => "DELETE"
    Head => "HEAD"
  }
}

///|
/// Raised when bytes are not a valid HTTP/1.1 response.
#derive(Eq, Debug)
pub(all) suberror HttpDecodeError {
  /// The status line is not `HTTP/1.x <code> <reason>`.
  MalformedStatusLine(String)
  /// A header line has no `:`.
  MalformedHeader(String)
  /// A chunk size line is not hexadecimal, or a chunk does not end with CRLF.
  MalformedChunk(String)
  /// The connection closed before the response was complete.
  TruncatedResponse
  /// The Content-Length value is not a number.
  MalformedContentLength(String)
}

///|
/// A complete HTTP response: the status code, the headers in the order received, and the body after the
/// transfer coding is removed.
#derive(Eq, Debug)
struct HttpResponse {
  status : Int32
  headers : Array[(String, String)]
  body : Bytes
}

///|
/// Makes a response. Tests and transports use it; the decoder makes responses from bytes.
pub fn HttpResponse::HttpResponse(
  status : Int32,
  headers : ArrayView[(String, String)],
  body : Bytes,
) -> HttpResponse {
  { status, headers: headers.to_owned(), body, }
}

///|
pub fn HttpResponse::status(self : HttpResponse) -> Int32 {
  self.status
}

///|
pub fn HttpResponse::body(self : HttpResponse) -> Bytes {
  self.body
}

///|
/// The body as text. Bytes that are not UTF-8 become replacement characters.
pub fn HttpResponse::text(self : HttpResponse) -> String {
  @utf8.decode_lossy(self.body)
}

///|
/// All headers in the order received. A name can occur more than once, such as `Set-Cookie`.
pub fn HttpResponse::headers(
  self : HttpResponse,
) -> ArrayView[(String, String)] {
  self.headers
}

///|
/// The value of the first header with this name, compared without letter case.
pub fn HttpResponse::header(self : HttpResponse, name : String) -> String? {
  let wanted = name.to_lower()
  for entry in self.headers {
    if entry.0.to_lower() == wanted {
      return Some(entry.1)
    }
  }
  None
}

///|
/// The result of an attempt to decode a response from the bytes received so far.
#derive(Eq, Debug)
pub(all) enum DecodeResult {
  /// The response is complete. `consumed` is the number of bytes that it used.
  Complete(HttpResponse, consumed~ : Int32)
  /// More bytes are necessary. Decode again with more bytes, or with `at_eof=true` when the connection closed.
  NeedMore
}

///|
let crlf : Bytes = b"\r\n"

///|
let header_end : Bytes = b"\r\n\r\n"

///|
fn latin1(view : BytesView) -> String {
  let builder = StringBuilder()
  for byte in view {
    builder.write_char(byte.to_int().unsafe_to_char())
  }
  builder.to_string()
}

///|
fn parse_decimal(text : String) -> Int32? {
  if text.is_empty() || text.length() > 10 {
    return None
  }
  let mut value = 0L
  for c in text {
    if c < '0' || c > '9' {
      return None
    }
    value = value * 10L + (c.to_int() - '0'.to_int()).to_int64()
  }
  if value > 2147483647L {
    None
  } else {
    Some(value.to_int())
  }
}

///|
fn parse_hex(text : String) -> Int32? {
  if text.is_empty() || text.length() > 7 {
    return None
  }
  let mut value = 0
  for c in text {
    let digit = if c >= '0' && c <= '9' {
      c.to_int() - '0'.to_int()
    } else if c >= 'a' && c <= 'f' {
      c.to_int() - 'a'.to_int() + 10
    } else if c >= 'A' && c <= 'F' {
      c.to_int() - 'A'.to_int() + 10
    } else {
      return None
    }
    value = value * 16 + digit
  }
  Some(value)
}

///|
/// The status code and headers of one header block, which ends before `\r\n\r\n`.
fn parse_head(
  head : BytesView,
) -> (Int32, Array[(String, String)]) raise HttpDecodeError {
  let text = latin1(head)
  let lines : Array[String] = text
    .split("\r\n")
    .map(l => l.to_owned())
    .collect()
  let status_line = lines[0]
  let parts : Array[String] = status_line
    .split(" ")
    .map(p => p.to_owned())
    .collect()
  if parts.length() < 2 || !parts[0].has_prefix("HTTP/1.") {
    raise MalformedStatusLine(status_line)
  }
  let status = match parse_decimal(parts[1]) {
    Some(code) if code >= 100 && code <= 999 => code
    _ => raise MalformedStatusLine(status_line)
  }
  let headers = []
  for line in lines[1:] {
    guard line.find(":") is Some(at) else { raise MalformedHeader(line) }
    headers.push((line[:at].trim().to_owned(), line[at + 1:].trim().to_owned()))
  }
  (status, headers)
}

///|
fn header_value(headers : Array[(String, String)], name : String) -> String? {
  for entry in headers {
    if entry.0.to_lower() == name {
      return Some(entry.1)
    }
  }
  None
}

///|
/// Decodes a chunked body that starts at `start`. Gives the body and the index after the last trailer, or
/// `None` when more bytes are necessary.
fn decode_chunked(
  data : BytesView,
  start : Int32,
) -> (Bytes, Int32)? raise HttpDecodeError {
  let body = @buffer.Buffer()
  let mut at = start
  while true {
    guard data[at:].find(crlf) is Some(line_length) else { return None }
    let size_line = latin1(data[at:at + line_length])
    let size_text = match size_line.find(";") {
      Some(semicolon) => size_line[:semicolon].trim().to_owned()
      None => size_line.trim().to_owned()
    }
    guard parse_hex(size_text) is Some(size) else {
      raise MalformedChunk(size_line)
    }
    at = at + line_length + 2
    if size == 0 {
      // Trailers end with an empty line.
      while true {
        guard data[at:].find(crlf) is Some(trailer_length) else { return None }
        at = at + trailer_length + 2
        if trailer_length == 0 {
          return Some((body.to_bytes(), at))
        }
      }
    }
    if data.length() < at + size + 2 {
      return None
    }
    body.write_bytesview(data[at:at + size])
    if !data[at + size:at + size + 2].equal_to_bytes(crlf) {
      raise MalformedChunk(size_line)
    }
    at = at + size + 2
  }
  None
}

///|
/// Decodes one HTTP/1.1 response from the bytes received so far. Set `at_eof` when the connection closed:
/// then a response without a length ends at the end of the bytes, and an incomplete response raises
/// `TruncatedResponse`. Informational responses (1xx) before the final response are skipped. Set
/// `head_request` for the response to a HEAD request: it has no body, whatever its `Content-Length` says.
pub fn decode_response(
  data : BytesView,
  at_eof~ : Bool = false,
  head_request~ : Bool = false,
) -> DecodeResult raise HttpDecodeError {
  let mut start = 0
  while true {
    guard data[start:].find(header_end) is Some(head_length) else {
      if at_eof {
        raise TruncatedResponse
      }
      return NeedMore
    }
    let (status, headers) = parse_head(data[start:start + head_length])
    let body_start = start + head_length + 4
    if status >= 100 && status < 200 && status != 101 {
      start = body_start
      continue
    }
    if head_request {
      return Complete({ status, headers, body: b"", }, consumed=body_start)
    }
    let chunked = match header_value(headers, "transfer-encoding") {
      Some(value) => value.to_lower().contains("chunked")
      None => false
    }
    if chunked {
      match decode_chunked(data, body_start) {
        Some((body, end)) =>
          return Complete({ status, headers, body, }, consumed=end)
        None => if at_eof { raise TruncatedResponse } else { return NeedMore }
      }
    }
    match header_value(headers, "content-length") {
      Some(value) => {
        guard parse_decimal(value) is Some(length) else {
          raise MalformedContentLength(value)
        }
        if data.length() < body_start + length {
          if at_eof {
            raise TruncatedResponse
          }
          return NeedMore
        }
        let body = data[body_start:body_start + length].to_owned()
        return Complete(
          { status, headers, body, },
          consumed=body_start + length,
        )
      }
      None => ()
    }
    if status == 204 || status == 304 {
      return Complete({ status, headers, body: b"", }, consumed=body_start)
    }
    // No length: the body ends when the connection closes.
    if !at_eof {
      return NeedMore
    }
    let body = data[body_start:].to_owned()
    return Complete({ status, headers, body, }, consumed=data.length())
  }
  NeedMore
}

///|
/// Encodes an HTTP/1.1 request with `Host`, `Connection: close` and, when there is a body, `Content-Length`.
/// `target` is the path and query, such as `/v1.44/_ping`.
pub fn encode_request(
  verb : HttpMethod,
  target : String,
  host~ : String = "docker",
  headers~ : ArrayView[(String, String)] = [],
  body? : Bytes,
) -> Bytes {
  let head = StringBuilder()
  head.write_string("\{verb.to_string()} \{target} HTTP/1.1\r\n")
  head.write_string("Host: \{host}\r\n")
  head.write_string("User-Agent: testcontainers-moonbit\r\n")
  head.write_string("Connection: close\r\n")
  for entry in headers {
    head.write_string("\{entry.0}: \{entry.1}\r\n")
  }
  match body {
    Some(bytes) => head.write_string("Content-Length: \{bytes.length()}\r\n")
    None =>
      if verb is (Post | Put) {
        head.write_string("Content-Length: 0\r\n")
      }
  }
  head.write_string("\r\n")
  let out = @buffer.Buffer()
  out.write_bytesview(@utf8.encode(head.to_string()))
  if body is Some(bytes) {
    out.write_bytesview(bytes)
  }
  out.to_bytes()
}
