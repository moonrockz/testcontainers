///|
/// Raised when a file cannot go into a tar archive.
#derive(Eq, Debug)
pub(all) suberror TarError {
  /// The path is empty, starts with `/`, or has an empty, `.` or `..` segment.
  InvalidTarPath(String)
  /// The path cannot be split into a ustar prefix of 155 bytes and a name of 100 bytes.
  TarPathTooLong(String)
}

///|
/// A regular file for a tar archive: a relative path such as `usr/share/nginx/html/index.html`, the
/// permission bits and the content.
#derive(Eq, Debug)
pub(all) struct TarEntry {
  path : String
  mode : Int32
  content : Bytes
}

///|
fn write_field(
  header : FixedArray[Byte],
  offset : Int32,
  value : BytesView,
) -> Unit {
  for i, byte in value {
    header[offset + i] = byte
  }
}

///|
/// `value` in octal with `width - 1` digits and a NUL at the end.
fn octal(value : Int64, width : Int32) -> Bytes {
  let digits = FixedArray::make(width, b'0')
  digits[width - 1] = b'\x00'
  let mut rest = value
  let mut i = width - 2
  while i >= 0 {
    digits[i] = (b'0'.to_int() + (rest % 8L).to_int()).to_byte()
    rest = rest / 8L
    i -= 1
  }
  Bytes::makei(width, i => digits[i])
}

///|
/// Splits a path into a ustar prefix and name.
fn split_path(path : String, bytes : Bytes) -> (Bytes, Bytes) raise TarError {
  if bytes.length() <= 100 {
    return (b"", bytes)
  }
  // Split at a `/` so that the name has at most 100 bytes and the prefix at most 155 bytes.
  let mut at = bytes.length() - 1
  while at > 0 {
    if bytes[at] == b'/' && bytes.length() - at - 1 <= 100 && at <= 155 {
      return (bytes[:at].to_owned(), bytes[at + 1:].to_owned())
    }
    at -= 1
  }
  raise TarPathTooLong(path)
}

///|
fn header_for(entry : TarEntry) -> FixedArray[Byte] raise TarError {
  if entry.path.is_empty() || entry.path.has_prefix("/") {
    raise InvalidTarPath(entry.path)
  }
  for segment in entry.path.split("/") {
    if segment.is_empty() || segment == "." || segment == ".." {
      raise InvalidTarPath(entry.path)
    }
  }
  let (prefix, name) = split_path(entry.path, @utf8.encode(entry.path))
  let header = FixedArray::make(512, b'\x00')
  write_field(header, 0, name)
  write_field(header, 100, octal((entry.mode & 0o7777).to_int64(), 8))
  write_field(header, 108, octal(0L, 8)) // uid
  write_field(header, 116, octal(0L, 8)) // gid
  write_field(header, 124, octal(entry.content.length().to_int64(), 12))
  write_field(header, 136, octal(0L, 12)) // mtime
  header[156] = b'0' // regular file
  write_field(header, 257, b"ustar\x00")
  write_field(header, 263, b"00")
  write_field(header, 345, prefix)
  // The checksum is the sum of the header bytes with the checksum field read as spaces.
  for i in 148..<156 {
    header[i] = b' '
  }
  let mut sum = 0L
  for byte in header {
    sum = sum + byte.to_int64()
  }
  write_field(header, 148, octal(sum, 7))
  header[155] = b' '
  header
}

///|
/// Writes a ustar archive with the files in the order given. Docker extracts it with `PUT /archive`, and it
/// makes the parent folders that do not exist.
pub fn tar_archive(entries : ArrayView[TarEntry]) -> Bytes raise TarError {
  let out = @buffer.Buffer()
  for entry in entries {
    let header = header_for(entry)
    out.write_bytesview(Bytes::makei(512, i => header[i]))
    out.write_bytesview(entry.content)
    let padding = (512 - entry.content.length() % 512) % 512
    for _ in 0..<padding {
      out.write_byte(b'\x00')
    }
  }
  // Two zero blocks end the archive.
  for _ in 0..<1024 {
    out.write_byte(b'\x00')
  }
  out.to_bytes()
}
