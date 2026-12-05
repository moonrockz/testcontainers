///|
test "docker_required reads true without letter case" {
  @expect.expect_all(s => {
    s.expect(@support.docker_required(Some("true"))).to_equal(true)
    s.expect(@support.docker_required(Some(" TRUE "))).to_equal(true)
    s.expect(@support.docker_required(Some("1"))).to_equal(false)
    s.expect(@support.docker_required(None)).to_equal(false)
  })
}

///|
test "README names the image of the code" {
  let readme = "# Postgres\n\nThe default image is `postgres:18.1-alpine`.\n"
  assert_eq(
    @support.readme_image_mismatch(readme, "postgres:18.1-alpine"),
    None,
  )
}

///|
test "README and code name different tags" {
  let readme = "# Postgres\n\nThe default image is `postgres:18.0-alpine`.\n"
  assert_eq(
    @support.readme_image_mismatch(readme, "postgres:18.1-alpine"),
    Some(
      "the README does not name the image `postgres:18.1-alpine`; it names postgres:18.0-alpine",
    ),
  )
  assert_eq(
    @support.readme_image_mismatch("# Postgres\n", "postgres:18.1-alpine"),
    Some(
      "the README does not name the image `postgres:18.1-alpine`; it names no tag of postgres",
    ),
  )
}
