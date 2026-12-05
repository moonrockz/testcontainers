///|
/// Raised when bytes are not a valid Docker multiplexed stream.
#derive(Eq, Debug)
pub(all) suberror FrameError {
  /// The data ends inside a frame header or a frame payload.
  TruncatedFrame(offset~ : Int32)
  /// The stream byte of a frame header is not 0, 1 or 2.
  UnknownStream(offset~ : Int32, stream~ : Int32)
}

///|
/// The stream of a Docker frame.
#derive(Eq, Debug)
pub(all) enum StreamKind {
  Stdin
  Stdout
  Stderr
}

///|
/// The standard output and the standard error of a container or a command, as separate values.
#derive(Eq, Debug)
pub(all) struct StreamOutput {
  stdout : Bytes
  stderr : Bytes
}

///|
/// The standard output as text. Bytes that are not UTF-8 become replacement characters.
pub fn StreamOutput::stdout_text(self : StreamOutput) -> String {
  @utf8.decode_lossy(self.stdout)
}

///|
/// The standard error as text.
pub fn StreamOutput::stderr_text(self : StreamOutput) -> String {
  @utf8.decode_lossy(self.stderr)
}

///|
/// Splits the multiplexed stream of logs or of a command without a TTY into standard output and standard
/// error. Each frame has an 8-byte header: the stream (0 stdin, 1 stdout, 2 stderr), three zero bytes and the
/// payload length as a big-endian 32-bit number.
pub fn demultiplex(data : BytesView) -> StreamOutput raise FrameError {
  let stdout = @buffer.Buffer()
  let stderr = @buffer.Buffer()
  let mut at = 0
  while at < data.length() {
    if data.length() - at < 8 {
      raise TruncatedFrame(offset=at)
    }
    let stream = data[at].to_int()
    let length = (data[at + 4].to_int() << 24) |
      (data[at + 5].to_int() << 16) |
      (data[at + 6].to_int() << 8) |
      data[at + 7].to_int()
    if length < 0 || data.length() - at - 8 < length {
      raise TruncatedFrame(offset=at)
    }
    let payload = data[at + 8:at + 8 + length]
    match stream {
      0 | 1 => stdout.write_bytesview(payload)
      2 => stderr.write_bytesview(payload)
      other => raise UnknownStream(offset=at, stream=other)
    }
    at = at + 8 + length
  }
  { stdout: stdout.to_bytes(), stderr: stderr.to_bytes(), }
}

///|
/// Encodes one frame. Tests use it to make multiplexed streams.
pub fn encode_frame(stream : StreamKind, payload : BytesView) -> Bytes {
  let out = @buffer.Buffer()
  out.write_byte(
    match stream {
      Stdin => b'\x00'
      Stdout => b'\x01'
      Stderr => b'\x02'
    },
  )
  out.write_byte(b'\x00')
  out.write_byte(b'\x00')
  out.write_byte(b'\x00')
  let length = payload.length()
  out.write_byte(((length >> 24) & 0xff).to_byte())
  out.write_byte(((length >> 16) & 0xff).to_byte())
  out.write_byte(((length >> 8) & 0xff).to_byte())
  out.write_byte((length & 0xff).to_byte())
  out.write_bytesview(payload)
  out.to_bytes()
}
