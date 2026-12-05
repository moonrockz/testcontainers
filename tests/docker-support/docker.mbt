///|
/// Runs `body` with a client for the Docker Engine. When no Docker Engine answers, it prints the skip line
/// and returns, unless `TESTCONTAINERS_REQUIRE_DOCKER` is `true`: then it raises the error.
pub async fn with_docker(
  test_name : String,
  body : async (@runtime.DockerClient) -> Unit,
) -> Unit {
  let required = @support.docker_required(
    @env.get_env_var("TESTCONTAINERS_REQUIRE_DOCKER"),
  )
  let client = @runtime.connect() catch {
    @tc.NoEndpointFound(..) | @tc.EngineDoesNotAnswer(..) if !required => {
      println(@support.skip_message(test_name))
      return
    }
    error => raise error
  }
  body(client)
}
