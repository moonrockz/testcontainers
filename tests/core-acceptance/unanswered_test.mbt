///|
#borrow(path)
extern "C" fn stale_socket(path : Bytes) -> Int32 = "tc_test_stale_socket"

///|
/// Scenario "Engine does not answer" of core/docker-endpoint: the endpoint is a Unix socket that refuses
/// connections.
async test "Engine does not answer" {
  if !@runtime.unix_sockets_supported() {
    @stdio.stdout.write(
      b"skipped: Unix sockets are not supported on this platform\n",
    )
    return
  }
  let path = "/tmp/tc-refused-\{@env.now()}.sock"
  guard stale_socket(@utf8.encode(path)) == 0 else {
    fail("cannot make \{path}")
  }
  let endpoint = @tc.Endpoint::parse("unix://\{path}")
  let result : Result[Unit, Error] = Ok(
    @runtime.DockerClient::for_endpoint(endpoint).ping(),
  ) catch {
    e => Err(e)
  }
  guard result is Err(@tc.EngineDoesNotAnswer(endpoint=named, reason~)) else {
    fail("expected a Docker-not-available error")
  }
  assert_eq(named, "unix://\{path}")
  assert_true(reason.to_lower().contains("refused"), msg=reason)
}
