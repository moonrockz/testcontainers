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
  let module_path = "../pkgs/testcontainers-artifactory/README.mbt.md"
  let package_path = "../pkgs/testcontainers-artifactory/src/README.mbt.md"
  for path in [module_path, package_path] {
    let readme = read_text(path)
    for
      image in [
        @artifactory.default_oss_image, @artifactory.default_jcr_image, @postgres.default_image,
      ] {
      assert_eq(@support.readme_image_mismatch(readme, image), None, msg=path)
    }
  }
  // The package README, which `mbt check` compiles, and the module README must stay the same.
  assert_eq(read_text(module_path), read_text(package_path))
}

///|
/// A request to the server with the admin credentials.
async fn admin_request(
  artifactory : @artifactory_runtime.ArtifactoryContainer,
  verb : @engine.HttpMethod,
  target : String,
  body? : Bytes,
) -> @engine.HttpResponse {
  let connection = artifactory.connection()
  @runtime.http_request(connection.host, connection.port, verb, target, body?, headers=[
    (
      "Authorization",
      @artifactory.basic_authorization(
        connection.admin_user,
        connection.admin_password,
      ),
    ),
  ])
}

///|
/// Whether the Docker Engine still has the container or the network.
async fn exists(
  client : @runtime.DockerClient,
  kind : String,
  id : String,
) -> Bool {
  let target = if kind == "networks" {
    "/\{@engine.api_version}/networks/\{id}"
  } else {
    "/\{@engine.api_version}/\{kind}/\{id}/json"
  }
  let response = client.send({
    verb: Get,
    target,
    body: None,
    content_type: None,
  })
  response.status() != 404
}

///|
/// The containers of the session, as the raw list answer.
async fn session_containers(session : @runtime.Session) -> String {
  let filter = "{\"label\":[\"org.testcontainers.session-id=\{session.id()}\"]}"
  let listed = session
    .client()
    .send({
      verb: Get,
      target: "/\{@engine.api_version}/containers/json?all=true&filters=\{@engine.query_escape(filter)}",
      body: None,
      content_type: None,
    })
  listed.text().trim().to_owned()
}

///|
/// Checks the scenarios of one running server: the edition, the database, the URLs and the example
/// repository. Gives the identifiers of the group.
async fn check_server(
  artifactory : @artifactory_runtime.ArtifactoryContainer,
  edition : @artifactory.Edition,
) -> Array[(String, String)] {
  // Scenarios "OSS request" and "JCR request".
  let version = admin_request(
    artifactory,
    Get,
    "/artifactory/api/system/version",
  )
  assert_eq(version.status(), 200, msg=version.text())
  assert_true(
    version.text().contains("\"license\" : \"\{edition.license()}\""),
    msg=version.text(),
  )
  // Scenario "Database in use".
  let database = artifactory.database().request().networks()[0]
  let server = artifactory.container().request().networks()[0]
  assert_eq(database.network(), server.network())
  // Scenario "Base URL".
  let connection = artifactory.connection()
  let base = "http://\{connection.host}:\{connection.port}"
  assert_eq(artifactory.base_url(), base)
  assert_eq(connection.api_url(), base + "/artifactory/api")
  // Scenarios "Upload and download" and "EULA accepted".
  let path = "/artifactory/\{@artifactory.example_repository}/a/b.txt"
  let uploaded = admin_request(artifactory, Put, path, body=b"hello")
  assert_eq(uploaded.status(), 201, msg=uploaded.text())
  let downloaded = admin_request(artifactory, Get, path)
  assert_eq(downloaded.text(), "hello")
  [
    ("containers", artifactory.container().id()),
    ("containers", artifactory.database().id()),
    ("networks", server.network().to_string()),
  ]
}

///|
/// The OSS and JCR servers start one after the other in one test, because each uses gigabytes of memory
/// and the tests of a package run at the same time.
async test "OSS and JCR servers" {
  in_session("OSS and JCR servers", session => {
    let ids = []
    let master_keys = []
    // Scenario "Scope ends with an error", on the OSS server.
    let result : Result[Unit, Error] = Ok(
      @artifactory_runtime.with_artifactory(
        session,
        @artifactory.ArtifactoryOssRequest(),
        oss => {
          ids.append(check_server(oss, Oss))
          master_keys.push(
            oss
            .container()
            .request()
            .env_value(@tc.EnvName("JF_SHARED_SECURITY_MASTERKEY")),
          )
          fail("body error")
        },
      ),
    ) catch {
      e => Err(e)
    }
    assert_true(result is Err(_))
    for entry in ids {
      assert_false(exists(session.client(), entry.0, entry.1), msg=entry.1)
    }
    @artifactory_runtime.with_artifactory(
      session,
      @artifactory.ArtifactoryJcrRequest().accept_eula(),
      jcr => {
        let _ = check_server(jcr, Jcr)
        master_keys.push(
          jcr
          .container()
          .request()
          .env_value(@tc.EnvName("JF_SHARED_SECURITY_MASTERKEY")),
        )
      },
    )
    // Scenario "Two servers".
    assert_true(master_keys[0] is Some(_))
    assert_true(master_keys[0] != master_keys[1])
  })
}

///|
async test "EULA not accepted" {
  in_session("EULA not accepted", session => {
    let result : Result[@artifactory_runtime.ArtifactoryContainer, Error] = Ok(
      @artifactory_runtime.run(session, @artifactory.ArtifactoryJcrRequest()),
    ) catch {
      e => Err(e)
    }
    guard result is Err(@artifactory.EulaNotAccepted(image~)) else {
      fail("expected an EULA error")
    }
    assert_eq(image, @artifactory.default_jcr_image)
    assert_eq(session_containers(session), "[]")
  })
}

///|
async test "Server does not start in time" {
  in_session("Server does not start in time", session => {
    let request = @artifactory.ArtifactoryOssRequest().with_startup_timeout(
      @tc.Duration::seconds(10),
    )
    let result : Result[@artifactory_runtime.ArtifactoryContainer, Error] = Ok(
      @artifactory_runtime.run(session, request),
    ) catch {
      e => Err(e)
    }
    guard result is Err(@runtime.NotReady(logs~, ..)) else {
      fail("expected a not-ready error")
    }
    assert_true(logs.length() > 0)
    assert_eq(session_containers(session), "[]")
  })
}
