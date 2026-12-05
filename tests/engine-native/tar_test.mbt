///|
/// The system `tar` lists the archive that `tar_archive` writes: the archive layout is valid ustar.
async test "system tar lists the archive" {
  let archive = @engine.tar_archive([
    { path: "etc/app/config.yml", mode: 0o644, content: b"key: value\n", },
    { path: "usr/local/bin/start.sh", mode: 0o755, content: b"#!/bin/sh\n", },
    { path: "\{"d".repeat(120)}/long-name.txt", mode: 0o644, content: b"", },
  ])
  let dir = "/tmp/testcontainers-engine-native"
  @fs.mkdir(dir, recursive=true, allow_existing=true)
  let path = "\{dir}/archive.tar"
  let file = @fs.create(path, allow_existing=true)
  file.write(archive)
  file.close()
  defer @fs.remove(path, allow_missing=true)
  let listing = @process.run("tar", ["-tf", path], stdout=Collect).stdout_text()
  let names : Array[String] = listing
    .split("\n")
    // tar on Windows ends each line with CRLF.
    .map(line => line.trim_end(chars="\r").to_owned())
    .filter(line => !line.is_empty())
    .collect()
  assert_eq(names, [
    "etc/app/config.yml",
    "usr/local/bin/start.sh",
    "\{"d".repeat(120)}/long-name.txt",
  ])
}
