///|
/// Runs `body` in a session, or skips when no Docker Engine answers.
async fn in_session(
  name : String,
  body : async (@runtime.Session) -> Unit,
) -> Unit {
  @docker.with_docker(name, client => {
    let session = @runtime.Session::open(client)
    defer @async.protect_from_cancel(() => session.close() catch { _ => () })
    body(session)
  })
}

///|
async fn read_text(path : String) -> String {
  let file = @fs.open(path, mode=ReadOnly)
  defer file.close()
  @utf8.decode_lossy(file.read_all())
}

///|
async test "README names the default images" {
  let module_path = "../pkgs/testcontainers-openartifact/README.mbt.md"
  let package_path = "../pkgs/testcontainers-openartifact/src/README.mbt.md"
  for path in [module_path, package_path] {
    let readme = read_text(path)
    for image in [@openartifact.default_image, @postgres.default_image] {
      assert_eq(@support.readme_image_mismatch(readme, image), None, msg=path)
    }
  }
  // The package README, which `mbt check` compiles, and the module README must stay the same.
  assert_eq(read_text(module_path), read_text(package_path))
}

///|
/// A GET request on the server, with the access token when `token` is given.
async fn api_get(
  openartifact : @openartifact_runtime.OpenArtifactContainer,
  target : String,
  token? : String,
) -> @engine.HttpResponse {
  let connection = openartifact.connection()
  let headers = match token {
    Some(token) => [("Authorization", "Bearer \{token}")]
    None => []
  }
  @runtime.http_request(
    connection.host(),
    connection.port(),
    Get,
    target,
    headers~,
  )
}

///|
/// Whether the Docker Engine still has the container or the network.
async fn exists(
  client : @runtime.DockerClient,
  kind : String,
  id : String,
) -> Bool {
  let response = client.send({
    verb: Get,
    target: if kind == "networks" {
      "/\{@engine.api_version}/networks/\{id}"
    } else {
      "/\{@engine.api_version}/\{kind}/\{id}/json"
    },
    body: None,
    content_type: None,
  })
  response.status() != 404
}

///|
async test "Default request" {
  in_session("Default request", session => {
    @openartifact_runtime.with_openartifact(
      session,
      @openartifact.OpenArtifactRequest(),
      openartifact => {
        let health = api_get(openartifact, "/health")
        assert_eq(health.status(), 200)
        guard @json.parse(health.text())
          is {
            "components": { "database": { "status": String(status), .. }, .. },
            ..
          } else {
          fail("no database status in \{health.text()}")
        }
        assert_eq(status, "ok")
        let connection = openartifact.connection()
        assert_eq(
          openartifact.base_url(),
          "http://\{connection.host()}:\{connection.port()}",
        )
        // The database runs on the network of the server.
        let database = openartifact.database().request().networks()[0]
        let server = openartifact.container().request().networks()[0]
        assert_eq(database.network(), server.network())
      },
    )
  })
}

///|
async test "Admin login" {
  in_session("Admin login", session => {
    let request = @openartifact.OpenArtifactRequest().with_admin_password(
      @openartifact.AdminPassword("correct-horse-battery"),
    )
    @openartifact_runtime.with_openartifact(session, request, openartifact => {
      let connection = openartifact.connection()
      let login = @runtime.http_request(
        connection.host(),
        connection.port(),
        Post,
        "/api/v1/auth/login",
        body=@openartifact.login_body(
          @openartifact.AdminPassword("correct-horse-battery"),
        ),
        content_type="application/json",
      )
      assert_eq(login.status(), 200, msg=login.text())
      assert_eq(connection.admin_user(), "admin")
      assert_eq(
        connection.admin_password().to_string(),
        "correct-horse-battery",
      )
    })
  })
}

///|
async test "Repositories exist" {
  in_session("Repositories exist", session => {
    let request = @openartifact.OpenArtifactRequest()
      .with_repository(@openartifact.RepositoryName("libs"), Maven)
      .with_repository(@openartifact.RepositoryName("web"), Npm)
    @openartifact_runtime.with_openartifact(session, request, openartifact => {
      let connection = openartifact.connection()
      let listed = api_get(
        openartifact,
        "/api/v1/repositories?limit=100",
        token=connection.access_token(),
      )
      // Scenario "Access token": the token works on the management API.
      assert_eq(listed.status(), 200, msg=listed.text())
      let found = []
      let entries = match @json.parse(listed.text()) {
        Array(entries) => entries
        { "items": Array(entries), .. }
        | { "repositories": Array(entries), .. } => entries
        _ => fail("unexpected answer \{listed.text()}")
      }
      for entry in entries {
        if entry is { "name": String(name), "format": String(format), .. } {
          found.push((name, format))
        }
      }
      assert_true(found.contains(("libs", "maven")), msg=listed.text())
      assert_true(found.contains(("web", "npm")), msg=listed.text())
      assert_eq(
        openartifact.repository_url(@openartifact.RepositoryName("libs")),
        "http://\{connection.host()}:\{connection.port()}/repos/libs/",
      )
    })
  })
}

///|
async test "Two containers" {
  in_session("Two containers", session => {
    let request = @openartifact.OpenArtifactRequest()
    let key = (c : @openartifact_runtime.OpenArtifactContainer) => {
      c.container().request().env_value(@tc.EnvName("OPENARTIFACT_SECRET_KEY"))
    }
    @openartifact_runtime.with_openartifact(session, request, first => {
      @openartifact_runtime.with_openartifact(session, request, second => {
        assert_true(key(first) is Some(_))
        assert_true(key(first) != key(second))
      })
    })
  })
}

///|
async test "Server exits during start" {
  in_session("Server exits during start", session => {
    // Alpine has no server, so the container exits before `GET /ready` succeeds.
    let request = @openartifact.OpenArtifactRequest().with_image(
      @tc.ImageReference("alpine:3.22"),
    )
    let result : Result[@openartifact_runtime.OpenArtifactContainer, Error] = Ok(
      @openartifact_runtime.run(session, request),
    ) catch {
      e => Err(e)
    }
    guard result is Err(@runtime.NotReady(exit_code~, ..)) else {
      fail("expected a not-ready error")
    }
    assert_eq(exit_code, Some(0))
    let leftovers = @runtime.Session::id(session)
    let client = session.client()
    let listed = client.send({
      verb: Get,
      target: "/\{@engine.api_version}/containers/json?all=true&filters=" +
      @engine.query_escape(
        "{\"label\":[\"org.testcontainers.session-id=\{leftovers}\"]}",
      ),
      body: None,
      content_type: None,
    })
    assert_eq(listed.text().trim(), "[]")
  })
}

///|
async test "Scope ends with an error" {
  in_session("Scope ends with an error", session => {
    let ids : Array[(String, String)] = []
    let result : Result[Unit, Error] = Ok(
      @openartifact_runtime.with_openartifact(
        session,
        @openartifact.OpenArtifactRequest(),
        openartifact => {
          ids.push(("containers", openartifact.container().id()))
          ids.push(("containers", openartifact.database().id()))
          let network = openartifact.container().request().networks()[0]
          ids.push(("networks", network.network().to_string()))
          fail("body error")
        },
      ),
    ) catch {
      e => Err(e)
    }
    assert_true(result is Err(_))
    assert_eq(ids.length(), 3)
    for entry in ids {
      assert_false(exists(session.client(), entry.0, entry.1), msg=entry.1)
    }
  })
}
