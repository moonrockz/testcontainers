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

///|
/// Checks that a module README names the default image of the module code, in backticks, such as
/// `` `postgres:18.1-alpine` ``. It gives `None` when the README names it, else a message that names the
/// image and the other tags of the same repository that the README names.
pub fn readme_image_mismatch(readme : String, image : String) -> String? {
  if readme.contains("`\{image}`") {
    return None
  }
  let repository = match image.rev_find(":") {
    Some(colon) => image[:colon].to_owned()
    None => image
  }
  let others = []
  for part in readme.split("`") {
    if part.has_prefix("\{repository}:") && !others.contains(part.to_owned()) {
      others.push(part.to_owned())
    }
  }
  let named = if others.is_empty() {
    "no tag of \{repository}"
  } else {
    others.join(", ")
  }
  Some("the README does not name the image `\{image}`; it names \{named}")
}
