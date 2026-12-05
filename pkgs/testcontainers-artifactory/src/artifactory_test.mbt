///|
fn keys(first : Int32) -> Bytes {
  Bytes::makei(64, i => (first + i).to_byte())
}

///|
test "server environment and readiness" {
  let container = @artifactory.server_request(
    @artifactory.ArtifactoryOssRequest(),
    @tc.NetworkName("tc-net"),
    keys(0),
  )
  assert_eq(container.image().to_string(), @artifactory.default_oss_image)
  assert_eq(
    container.env_value(@tc.EnvName("JF_SHARED_DATABASE_URL")),
    Some("jdbc:postgresql://artifactory-db:5432/artifactory"),
  )
  assert_eq(
    container.env_value(@tc.EnvName("JF_SHARED_SECURITY_MASTERKEY")),
    Some(@artifactory.hex(keys(0)[0:32])),
  )
  assert_eq(container.exposed_ports()[0].to_string(), "8082/tcp")
  let wait = container.effective_wait().unwrap()
  guard wait.checks() is [Http(path~, ..)] else { fail("one HTTP check") }
  assert_eq(path.to_string(), "/artifactory/api/system/ping")
  assert_true(wait.timeout() == @artifactory.startup_timeout())
  let quick = @artifactory.server_request(
    @artifactory.ArtifactoryOssRequest().with_startup_timeout(
      @tc.Duration::seconds(10),
    ),
    @tc.NetworkName("tc-net"),
    keys(0),
  )
  assert_true(
    quick.effective_wait().unwrap().timeout() == @tc.Duration::seconds(10),
  )
}

///|
test "two servers get other keys" {
  let first = @artifactory.environment(keys(0))
  let second = @artifactory.environment(keys(64))
  assert_true(first != second)
  let wrong : Result[Array[(String, String)], @artifactory.ArtifactoryError] = Ok(
    @artifactory.environment(b"short"),
  ) catch {
    e => Err(e)
  }
  assert_eq(wrong, Err(WrongKeyBytes(5)))
}

///|
test "JCR needs the EULA acceptance" {
  let plain = @artifactory.ArtifactoryJcrRequest()
  let refused : Result[Unit, @artifactory.ArtifactoryError] = Ok(
    @artifactory.ArtifactoryRequest::check_startable(plain),
  ) catch {
    e => Err(e)
  }
  assert_eq(refused, Err(EulaNotAccepted(image=@artifactory.default_jcr_image)))
  let accepted = plain.accept_eula()
  assert_true(accepted.eula_accepted())
  @artifactory.ArtifactoryRequest::check_startable(accepted)
  @artifactory.ArtifactoryRequest::check_startable(
    @artifactory.ArtifactoryOssRequest(),
  )
  assert_eq(@artifactory.ArtifactoryRequest::edition(accepted), Jcr)
}

///|
test "connection URLs" {
  let connection : @artifactory.ArtifactoryConnection = {
    host: "localhost",
    port: 49700,
    edition: Oss,
    admin_user: "admin",
    admin_password: "password",
  }
  assert_eq(connection.base_url(), "http://localhost:49700")
  assert_eq(connection.api_url(), "http://localhost:49700/artifactory/api")
  assert_eq(
    connection.repository_url(),
    "http://localhost:49700/artifactory/example-repo-local/",
  )
  assert_eq(@artifactory.Edition::Oss.license(), "Artifactory OSS")
}

///|
test "EULA acceptance call" {
  assert_eq(
    @artifactory.basic_authorization("admin", "password"),
    "Basic YWRtaW46cGFzc3dvcmQ=",
  )
  assert_eq(
    @artifactory.eula_accept_headers()[1],
    ("X-Requested-With", "XMLHttpRequest"),
  )
  @artifactory.check_eula_accepted(200, "")
  let refused : Result[Unit, @artifactory.ArtifactoryError] = Ok(
    @artifactory.check_eula_accepted(503, "not ready"),
  ) catch {
    e => Err(e)
  }
  assert_eq(refused, Err(EulaAcceptFailed(status=503, message="not ready")))
}
