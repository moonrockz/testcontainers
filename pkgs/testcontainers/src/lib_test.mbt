///|
test "version is the workspace version" {
  inspect(@testcontainers.version(), content="0.1.0")
}
