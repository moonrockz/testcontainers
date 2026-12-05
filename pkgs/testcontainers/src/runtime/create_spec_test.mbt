///|
test "create spec from a request" {
  let request = @tc.ContainerRequest::from_image("postgres:18-alpine")
    .with_exposed_port_text("5432")
    .with_env_text("POSTGRES_PASSWORD", "test")
    .with_label_text("app", "items")
    .with_command(@tc.CommandLine(["postgres", "-c", "fsync=off"]))
    .with_network(@tc.NetworkName("net1"), aliases=[@tc.NetworkAlias("db")])
  let spec = @runtime.create_spec(request, [("org.testcontainers", "true")])
  assert_eq(spec.image, "postgres:18-alpine")
  assert_eq(spec.env, ["POSTGRES_PASSWORD=test"])
  assert_eq(spec.labels, [("app", "items"), ("org.testcontainers", "true")])
  assert_eq(spec.exposed_ports, ["5432/tcp"])
  assert_eq(spec.cmd, Some(["postgres", "-c", "fsync=off"]))
  assert_eq(spec.entrypoint, None)
  assert_eq(spec.network, Some({ network: "net1", aliases: ["db"], }))
}
