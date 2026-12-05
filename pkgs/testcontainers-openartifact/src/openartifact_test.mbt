///|
fn keys(first : Byte) -> Bytes {
  Bytes::makei(64, i => (first.to_int() + i).to_byte())
}

///|
test "repository name rules" {
  for good in ["libs", "a", "npm_hosted-1", "9lives", "x".repeat(100)] {
    assert_eq(@openartifact.RepositoryName(good).to_string(), good)
  }
  for bad in ["", "Bad Name", "-libs", "_libs", "libs.x", "x".repeat(101)] {
    let result : Result[
      @openartifact.RepositoryName,
      @openartifact.OpenArtifactSettingError,
    ] = Ok(@openartifact.RepositoryName(bad)) catch { e => Err(e) }
    assert_eq(result, Err(InvalidRepositoryName(bad)), msg=bad)
  }
}

///|
test "admin password rule" {
  let short : Result[
    @openartifact.AdminPassword,
    @openartifact.OpenArtifactSettingError,
  ] = Ok(@openartifact.AdminPassword("short-pass1")) catch { e => Err(e) }
  assert_eq(short, Err(AdminPasswordTooShort(11)))
  assert_eq(
    @openartifact.AdminPassword("twelve-chars").to_string(),
    "twelve-chars",
  )
  let request = @openartifact.OpenArtifactRequest().with_admin_password(
    @openartifact.AdminPassword("correct-horse-battery"),
  )
  assert_eq(request.admin_password().to_string(), "correct-horse-battery")
  assert_eq(
    @openartifact.OpenArtifactRequest().admin_password().to_string(),
    @openartifact.default_admin_password,
  )
}

///|
test "server environment" {
  let request = @openartifact.OpenArtifactRequest()
  let container = request.to_container_request(
    @tc.NetworkName("tc-net"),
    keys(b'\x00'),
  )
  assert_eq(
    container.env_value(@tc.EnvName("OPENARTIFACT_SECRET_KEY")),
    Some(@openartifact.hex(keys(b'\x00')[0:32])),
  )
  assert_eq(
    container.env_value(@tc.EnvName("AUTH_HMAC_KEY")),
    Some(@openartifact.hex(keys(b'\x00')[32:64])),
  )
  assert_eq(
    container.env_value(@tc.EnvName("DB_HOST")),
    Some("openartifact-db"),
  )
  assert_eq(container.exposed_ports()[0].to_string(), "8080/tcp")
  guard container.effective_wait().unwrap().checks() is [Http(path~, ..)] else {
    fail("expected one HTTP check")
  }
  assert_eq(path.to_string(), "/ready")
  // Other random bytes give other keys.
  let other = request.to_container_request(
    @tc.NetworkName("tc-net"),
    keys(b'\x40'),
  )
  assert_true(
    other.env_value(@tc.EnvName("OPENARTIFACT_SECRET_KEY")) !=
    container.env_value(@tc.EnvName("OPENARTIFACT_SECRET_KEY")),
  )
  let wrong : Result[
    Array[(String, String)],
    @openartifact.OpenArtifactSettingError,
  ] = Ok(request.environment(b"short")) catch { e => Err(e) }
  assert_eq(wrong, Err(WrongKeyBytes(5)))
}

///|
test "database request" {
  let database = @openartifact.database_request(@tc.NetworkName("tc-net"))
  assert_eq(database.image().to_string(), "postgres:18.7-alpine")
  let attachment = database.networks()[0]
  assert_eq(attachment.network().to_string(), "tc-net")
  assert_eq(attachment.aliases().to_owned().map(a => a.to_string()), [
    "openartifact-db",
  ])
}

///|
test "login session from Set-Cookie headers" {
  let session = @openartifact.login_session([
    ("Content-Type", "application/json"),
    ("Set-Cookie", "oa_session=s1; Path=/; HttpOnly; SameSite=Lax"),
    ("set-cookie", "oa_csrf=c1; Path=/; SameSite=Lax"),
  ])
  assert_eq(session, Some({ session: "s1", csrf: "c1", }))
  assert_eq(session.unwrap().headers(), [
    ("Cookie", "oa_session=s1; oa_csrf=c1"),
    ("X-CSRF-Token", "c1"),
  ])
  assert_eq(
    @openartifact.login_session([("Set-Cookie", "oa_session=s1; Path=/")]),
    None,
  )
}

///|
test "request bodies" {
  assert_eq(
    @utf8.decode_lossy(
      @openartifact.login_body(@openartifact.AdminPassword("long-password")),
    ),
    "{\"username\":\"admin\",\"password\":\"long-password\"}",
  )
  assert_eq(
    @utf8.decode_lossy(
      @openartifact.repository_body(@openartifact.RepositoryName("libs"), Maven),
    ),
    "{\"name\":\"libs\",\"format\":\"maven\"}",
  )
  assert_eq(
    @utf8.decode_lossy(@openartifact.token_body()),
    "{\"name\":\"testcontainers\",\"kind\":\"access\"}",
  )
}

///|
test "answers" {
  assert_eq(
    @openartifact.decode_token(201, "{\"id\":\"1\",\"token\":\"oa_abc\"}"),
    "oa_abc",
  )
  let libs = @openartifact.RepositoryName("libs")
  let refused : Result[Unit, @openartifact.OpenArtifactApiError] = Ok(
    @openartifact.check_repository_created(
      libs, 409, "{\"error\":\"repository already exists\",\"code\":\"conflict\"}",
    ),
  ) catch {
    e => Err(e)
  }
  guard refused is Err(RepositoryCreateFailed(name~, status~, message~)) else {
    fail("expected a repository error")
  }
  assert_eq((name, status, message), ("libs", 409, "repository already exists"))
  let no_token : Result[String, @openartifact.OpenArtifactApiError] = Ok(
    @openartifact.decode_token(403, "forbidden"),
  ) catch {
    e => Err(e)
  }
  guard no_token is Err(TokenCreateFailed(message~, ..)) else {
    fail("expected a token error")
  }
  assert_eq(message, "forbidden")
}

///|
test "connection URLs" {
  let libs = @openartifact.RepositoryName("libs")
  let connection = @openartifact.OpenArtifactConnection(
    "localhost",
    49600,
    @openartifact.AdminPassword("openartifact-test-admin"),
    "oa_abc",
    [libs],
  )
  assert_eq(connection.base_url(), "http://localhost:49600")
  assert_eq(connection.admin_user(), "admin")
  assert_eq(connection.access_token(), "oa_abc")
  assert_eq(
    connection.repository_url(libs),
    "http://localhost:49600/repos/libs/",
  )
  assert_eq(connection.repository_urls(), [
    (libs, "http://localhost:49600/repos/libs/"),
  ])
}

///|
test "connection rules" {
  let password = @openartifact.AdminPassword("openartifact-test-admin")
  for port in [0, 65536] {
    let result : Result[
      @openartifact.OpenArtifactConnection,
      @openartifact.OpenArtifactSettingError,
    ] = Ok(
      @openartifact.OpenArtifactConnection("localhost", port, password, "t", []),
    ) catch {
      e => Err(e)
    }
    assert_eq(result, Err(InvalidPort(port)), msg=port.to_string())
  }
  // The connection copies the repositories, so a later change to the caller's array does not change it.
  let names = [@openartifact.RepositoryName("libs")]
  let connection = @openartifact.OpenArtifactConnection(
    "localhost", 65535, password, "t", names,
  )
  names.push(@openartifact.RepositoryName("web"))
  assert_eq(connection.repositories().length(), 1)
}
