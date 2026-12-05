///|
test "docker_required reads true without letter case" {
  @expect.expect_all(s => {
    s.expect(@support.docker_required(Some("true"))).to_equal(true)
    s.expect(@support.docker_required(Some(" TRUE "))).to_equal(true)
    s.expect(@support.docker_required(Some("1"))).to_equal(false)
    s.expect(@support.docker_required(None)).to_equal(false)
  })
}
