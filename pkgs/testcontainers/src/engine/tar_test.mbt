///|
fn header_text(archive : Bytes, offset : Int32, length : Int32) -> String {
  let builder = StringBuilder()
  for i in offset..<(offset + length) {
    if archive[i] != b'\x00' {
      builder.write_char(archive[i].to_int().unsafe_to_char())
    }
  }
  builder.to_string()
}

///|
test "one file archive layout" {
  let archive = @engine.tar_archive([
    { path: "tmp/greeting.txt", mode: 0o644, content: b"hello", },
  ])
  // One header, one padded data block and two end blocks.
  assert_eq(archive.length(), 512 * 4)
  assert_eq(header_text(archive, 0, 100), "tmp/greeting.txt")
  assert_eq(header_text(archive, 100, 8), "0000644")
  assert_eq(header_text(archive, 124, 12), "00000000005")
  assert_eq(header_text(archive, 257, 6), "ustar")
  assert_eq(header_text(archive, 512, 5), "hello")
}

///|
test "checksum is the sum of the header with spaces in the checksum field" {
  let archive = @engine.tar_archive([{ path: "a", mode: 0o755, content: b"x", }])
  let mut sum = 0
  for i in 0..<512 {
    sum += if i >= 148 && i < 156 { 32 } else { archive[i].to_int() }
  }
  let stored = header_text(archive, 148, 6)
  let mut parsed = 0
  for c in stored {
    parsed = parsed * 8 + (c.to_int() - '0'.to_int())
  }
  assert_eq(parsed, sum)
}

///|
test "long paths use the ustar prefix" {
  let folder = "d".repeat(120)
  let archive = @engine.tar_archive([
    { path: "\{folder}/file.txt", mode: 0o644, content: b"", },
  ])
  assert_eq(header_text(archive, 0, 100), "file.txt")
  assert_eq(header_text(archive, 345, 155), folder)
  let too_long : Result[_, @engine.TarError] = Ok(
    @engine.tar_archive([{ path: "x".repeat(101), mode: 0o644, content: b"", }]),
  ) catch {
    e => Err(e)
  }
  assert_true(too_long is Err(TarPathTooLong(_)))
}

///|
test "invalid paths" {
  for bad in ["", "/etc/passwd", "a/../b", "a//b", "./a"] {
    let result : Result[_, @engine.TarError] = Ok(
      @engine.tar_archive([{ path: bad, mode: 0o644, content: b"", }]),
    ) catch {
      e => Err(e)
    }
    assert_true(result is Err(InvalidTarPath(_)), msg=bad)
  }
}
