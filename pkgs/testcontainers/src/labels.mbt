///|
/// The label that marks each resource of the library.
pub let base_label : String = "org.testcontainers"

///|
/// The label with the session identifier. Ryuk removes the resources that have it.
pub let session_id_label : String = "org.testcontainers.session-id"

///|
/// The labels that the library adds to each container and network of a session.
pub fn session_labels(session_id : String) -> Array[(String, String)] {
  [
    (base_label, "true"),
    ("org.testcontainers.lang", "moonbit"),
    ("org.testcontainers.version", version()),
    (session_id_label, session_id),
  ]
}

///|
/// Raised when a session identifier cannot be made.
#derive(Eq, Debug)
pub(all) suberror SessionIdError {
  /// The random source gave a number of bytes other than 16.
  WrongRandomLength(Int32)
}

///|
/// The session identifier for 16 random bytes: 32 lower-case hexadecimal characters.
pub fn session_id_from_bytes(bytes : BytesView) -> String raise SessionIdError {
  if bytes.length() != 16 {
    raise WrongRandomLength(bytes.length())
  }
  let hex = "0123456789abcdef"
  let builder = StringBuilder()
  for byte in bytes {
    builder.write_char(hex[byte.to_int() >> 4].unsafe_to_char())
    builder.write_char(hex[byte.to_int() & 15].unsafe_to_char())
  }
  builder.to_string()
}

///|
/// The last `count` lines of `text`, without an empty last line.
pub fn last_lines(text : String, count : Int32) -> Array[String] {
  let lines : Array[String] = text.split("\n").map(l => l.to_owned()).collect()
  if lines.last() is Some("") {
    lines.pop() |> ignore
  }
  if lines.length() <= count {
    lines
  } else {
    lines[lines.length() - count:].to_owned()
  }
}
