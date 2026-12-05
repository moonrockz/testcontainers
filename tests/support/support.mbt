///|
/// Whether the test run requires a Docker Engine. CI sets `TESTCONTAINERS_REQUIRE_DOCKER=true`, so that a
/// Docker test cannot pass without Docker.
pub fn docker_required(value : String?) -> Bool {
  match value {
    Some(text) => text.trim().to_lower() == "true"
    None => false
  }
}

///|
/// The line that a Docker test prints when it does not run.
pub fn skip_message(test_name : String) -> String {
  "skipped: Docker is not available (\{test_name})"
}
