///|
/// The logs that Docker 29 gave for `echo out; echo err >&2`.
let recorded_logs : Bytes = b"\x01\x00\x00\x00\x00\x00\x00\x04out\n\x02\x00\x00\x00\x00\x00\x00\x04err\n"

///|
test "demultiplex recorded logs" {
  let output = @engine.demultiplex(recorded_logs)
  assert_eq(output.stdout_text(), "out\n")
  assert_eq(output.stderr_text(), "err\n")
}

///|
test "encode and demultiplex many frames" {
  let data = @buffer.Buffer()
  data.write_bytesview(@engine.encode_frame(Stdout, b"a"))
  data.write_bytesview(@engine.encode_frame(Stderr, b"b"))
  data.write_bytesview(@engine.encode_frame(Stdout, b""))
  data.write_bytesview(@engine.encode_frame(Stdout, b"c"))
  let output = @engine.demultiplex(data.to_bytes())
  assert_eq(output.stdout_text(), "ac")
  assert_eq(output.stderr_text(), "b")
}

///|
test "truncated and unknown frames" {
  for cut in 1..<recorded_logs.length() {
    if cut == 12 {
      // 12 bytes is the first frame complete.
      continue
    }
    let result : Result[_, @engine.FrameError] = Ok(
      @engine.demultiplex(recorded_logs[:cut]),
    ) catch {
      e => Err(e)
    }
    assert_true(result is Err(TruncatedFrame(..)), msg="cut at \{cut}")
  }
  let unknown : Result[_, @engine.FrameError] = Ok(
    @engine.demultiplex(b"\x05\x00\x00\x00\x00\x00\x00\x00"),
  ) catch {
    e => Err(e)
  }
  assert_true(unknown is Err(UnknownStream(stream=5, ..)))
}
