///|
test "session labels" {
  let labels = @testcontainers.session_labels(
    "0123456789abcdef0123456789abcdef",
  )
  assert_true(labels.contains(("org.testcontainers", "true")))
  assert_true(labels.contains(("org.testcontainers.lang", "moonbit")))
  assert_true(
    labels.contains(
      ("org.testcontainers.session-id", "0123456789abcdef0123456789abcdef"),
    ),
  )
  assert_true(
    labels.contains(("org.testcontainers.version", @testcontainers.version())),
  )
}

///|
test "session identifier from 16 bytes" {
  let id = @testcontainers.session_id_from_bytes(
    b"\x00\x01\x7f\x80\xff\x10\x20\x30\x40\x50\x60\x70\x80\x90\xa0\xb0",
  )
  assert_eq(id, "00017f80ff102030405060708090a0b0")
  let short : Result[_, @testcontainers.SessionIdError] = Ok(
    @testcontainers.session_id_from_bytes(b"\x00"),
  ) catch {
    e => Err(e)
  }
  assert_eq(short, Err(WrongRandomLength(1)))
}

///|
test "last lines" {
  assert_eq(@testcontainers.last_lines("a\nb\nc\n", 2), ["b", "c"])
  assert_eq(@testcontainers.last_lines("a\nb", 5), ["a", "b"])
  assert_eq(@testcontainers.last_lines("", 5), [])
}
