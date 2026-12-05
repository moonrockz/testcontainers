///|
fn env_from(pairs : Array[(String, String)]) -> (String) -> String? {
  let map = Map::from_array(pairs)
  name => map.get(name)
}

///|
test "reaper defaults" {
  let settings = @testcontainers.ReaperSettings::from_env(env_from([]))
  assert_false(settings.disabled)
  assert_false(settings.privileged)
  assert_eq(settings.image.to_string(), "testcontainers/ryuk:0.14.0")
  assert_eq(settings.socket_path, "/var/run/docker.sock")
}

///|
test "reaper settings from the environment" {
  let settings = @testcontainers.ReaperSettings::from_env(
    env_from([
      ("TESTCONTAINERS_RYUK_DISABLED", "true"),
      ("TESTCONTAINERS_RYUK_CONTAINER_IMAGE", "registry.example.com/ryuk:1.0"),
      ("TESTCONTAINERS_RYUK_CONTAINER_PRIVILEGED", "TRUE"),
      ("TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE", "/run/user/1000/docker.sock"),
    ]),
  )
  assert_true(settings.disabled)
  assert_true(settings.privileged)
  assert_eq(settings.image.to_string(), "registry.example.com/ryuk:1.0")
  assert_eq(settings.socket_path, "/run/user/1000/docker.sock")
  let not_disabled = @testcontainers.ReaperSettings::from_env(
    env_from([("TESTCONTAINERS_RYUK_DISABLED", "false")]),
  )
  assert_false(not_disabled.disabled)
}

///|
test "filter line" {
  assert_eq(
    @testcontainers.ryuk_filter_line("abc"),
    "label=org.testcontainers.session-id=abc\n",
  )
}
