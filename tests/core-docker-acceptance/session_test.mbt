///|
/// The labels of a container, from the raw inspect answer.
async fn container_labels(
  client : @runtime.DockerClient,
  id : String,
) -> Map[String, @json.Json] {
  let response = client.send(@engine.container_inspect(id))
  guard @json.parse(response.text())
    is { "Config": { "Labels": Object(labels), .. }, .. } else {
    fail("no labels in the inspect answer")
  }
  labels
}

///|
async test "Labels on a container" {
  in_session("Labels on a container", session => {
    @runtime.with_container(session, shell("sleep 60"), container => {
      let labels = container_labels(session.client(), container.id())
      assert_eq(
        labels.get("org.testcontainers.session-id"),
        Some(@json.Json::string(session.id())),
      )
      assert_eq(
        labels.get("org.testcontainers.lang"),
        Some(@json.Json::string("moonbit")),
      )
      assert_eq(
        labels.get("org.testcontainers"),
        Some(@json.Json::string("true")),
      )
    })
  })
}

///|
async test "Two sessions" {
  @docker.with_docker("Two sessions", client => {
    let disabled = {
      ..@tc.ReaperSettings::from_env(_ => None),
      disabled: true,
    }
    let first = @runtime.Session::open(client, reaper=disabled)
    let second = @runtime.Session::open(client, reaper=disabled)
    assert_eq(first.id().length(), 32)
    assert_true(
      first
      .id()
      .iter()
      .all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')),
    )
    assert_true(first.id() != second.id())
  })
}

///|
async test "Reaper registered" {
  @docker.with_docker("Reaper registered", client => {
    let settings = {
      ..@tc.ReaperSettings::from_env(_ => None),
      disabled: false,
    }
    let session = @runtime.Session::open(client, reaper=settings)
    defer @async.protect_from_cancel(() => session.close() catch { _ => () })
    guard session.reaper() is Some(reaper) else { fail("no reaper") }
    let inspect = @engine.decode_container_inspect(
      client.send(@engine.container_inspect(reaper.container_id())),
    )
    assert_true(inspect.running)
    let labels = container_labels(client, reaper.container_id())
    assert_eq(
      labels.get("org.testcontainers.ryuk"),
      Some(@json.Json::string("true")),
    )
    assert_eq(labels.get("org.testcontainers.session-id"), None)
  })
}

///|
async test "Reaper disabled" {
  @docker.with_docker("Reaper disabled", client => {
    let disabled = {
      ..@tc.ReaperSettings::from_env(_ => None),
      disabled: true,
    }
    let session = @runtime.Session::open(client, reaper=disabled)
    defer @async.protect_from_cancel(() => session.close() catch { _ => () })
    assert_true(session.reaper() is None)
    let mut id = ""
    @runtime.with_container(session, shell("sleep 60"), container => {
      id = container.id()
    })
    assert_false(container_exists(client, id))
  })
}

///|
async test "No acknowledgement" {
  @docker.with_docker("No acknowledgement", client => {
    // NGINX accepts the connection on port 80 and never answers ACK.
    let settings = {
      ..@tc.ReaperSettings::from_env(_ => None),
      image: @tc.ImageReference(nginx),
    }
    let result : Result[@runtime.Reaper, Error] = Ok(
      @runtime.start_reaper(
        client,
        @runtime.new_session_id(),
        settings,
        port=@tc.ExposedPort::parse("80"),
        ack_timeout_ms=2000,
      ),
    ) catch {
      e => Err(e)
    }
    guard result is Err(@runtime.ReaperFailed(message~)) else {
      fail("expected a reaper error")
    }
    assert_true(message.contains("TESTCONTAINERS_RYUK_DISABLED"), msg=message)
  })
}

///|
async test "Leftover container" {
  @docker.with_docker("Leftover container", client => {
    let disabled = {
      ..@tc.ReaperSettings::from_env(_ => None),
      disabled: true,
    }
    let session = @runtime.Session::open(client, reaper=disabled)
    let container = @runtime.Container::start(session, shell("sleep 60"))
    session.close()
    assert_false(container_exists(client, container.id()))
  })
}

///|
async test "Reach by alias" {
  in_session("Reach by alias", session => {
    @runtime.with_network(session, network => {
      let database = shell("sleep 60").with_network(network.name(), aliases=[
        @tc.NetworkAlias("db"),
      ])
      let client_request = shell("sleep 60").with_network(network.name())
      @runtime.with_container(session, database, db => {
        let inspect = @engine.decode_container_inspect(
          session.client().send(@engine.container_inspect(db.id())),
        )
        let address = inspect.networks.filter(n => {
            n.0 == network.name().to_string()
          })[0].1
        @runtime.with_container(session, client_request, other => {
          let result = other.exec(@tc.CommandLine(["getent", "hosts", "db"]))
          assert_eq(result.exit_code, 0)
          assert_true(result.stdout.has_prefix(address), msg=result.stdout)
        })
      })
    })
  })
}

///|
async test "Network removed" {
  in_session("Network removed", session => {
    let id = @runtime.with_network(session, network => network.id())
    let response = session
      .client()
      .send({
        verb: Get,
        target: "/\{@engine.api_version}/networks/\{id}",
        body: None,
        content_type: None,
      })
    assert_eq(response.status(), 404)
  })
}
