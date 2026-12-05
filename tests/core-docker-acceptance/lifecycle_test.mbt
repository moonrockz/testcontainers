///|
let alpine : String = "alpine:3.22"

///|
let nginx : String = "nginx:1.29-alpine"

///|
/// A request that runs `script` in Alpine with `sh -c`.
fn shell(script : String) -> @tc.ContainerRequest raise {
  @tc.ContainerRequest::from_image(alpine).with_command(
    @tc.CommandLine(["sh", "-c", script]),
  )
}

///|
/// Whether the Docker Engine still has the container.
async fn container_exists(client : @runtime.DockerClient, id : String) -> Bool {
  client.send(@engine.container_inspect(id)).status() != 404
}

///|
/// Runs `body` in a session, or skips when no Docker Engine answers.
async fn in_session(
  name : String,
  body : async (@runtime.Session) -> Unit,
) -> Unit {
  @docker.with_docker(name, client => {
    let session = @runtime.Session::for_client(client)
    defer @async.protect_from_cancel(() => session.close() catch { _ => () })
    body(session)
  })
}

///|
async test "Start with a missing image" {
  in_session("Start with a missing image", session => {
    let client = session.client()
    // In CI the image is missing. Elsewhere, remove it only when the run requires Docker, so that a local
    // run does not remove images of the developer.
    if @env.get_env_var("TESTCONTAINERS_REQUIRE_DOCKER") == Some("true") {
      let _ = client.send({
        verb: Delete,
        target: "/\{@engine.api_version}/images/\{nginx}",
        body: None,
        content_type: None,
      })
    }
    let request = @tc.ContainerRequest::from_image(nginx)
      .with_exposed_port_text("80")
      .with_pull_policy(IfMissing)
    @runtime.with_container(session, request, container => {
      let found = client.send(@engine.image_inspect(nginx))
      assert_eq(found.status(), 200)
      assert_false(container.is_removed())
    })
  })
}

///|
async test "Files are present at start" {
  in_session("Files are present at start", session => {
    let request = shell("cat /opt/greeting.txt; sleep 60")
      .with_file(
        @tc.ContainerFile(
          @tc.ContainerPath("/opt/greeting.txt"),
          b"hello from a file\n",
        ),
      )
      .with_wait(@tc.WaitStrategy::log_message("hello from a file"))
    @runtime.with_container(session, request, container => {
      assert_true(container.logs().stdout_text().contains("hello from a file"))
    })
  })
}

///|
async test "Mapped port and port not exposed" {
  in_session("Mapped port and port not exposed", session => {
    let request = @tc.ContainerRequest::from_image(nginx).with_exposed_port_text(
      "80",
    )
    @runtime.with_container(session, request, container => {
      let port = container.mapped_port(@tc.ExposedPort::parse("80"))
      let inspect = @engine.decode_container_inspect(
        session.client().send(@engine.container_inspect(container.id())),
      )
      let published = inspect.ports.filter(p => p.0 == "80/tcp")[0].1
      assert_true(published.iter().any(b => b.host_port == port))
      assert_eq(container.host(), session.client().host())
      let missing : Result[Int32, Error] = Ok(
        container.mapped_port(@tc.ExposedPort::parse("6379")),
      ) catch {
        e => Err(e)
      }
      guard missing is Err(@runtime.PortNotExposed(name)) else {
        fail("expected a port-not-exposed error")
      }
      assert_eq(name, "6379/tcp")
    })
  })
}

///|
async test "Command output" {
  in_session("Command output", session => {
    @runtime.with_container(session, shell("sleep 60"), container => {
      let result = container.exec(
        @tc.CommandLine(["sh", "-c", "echo out; echo err >&2; exit 3"]),
      )
      assert_eq(result, { exit_code: 3, stdout: "out\n", stderr: "err\n", })
    })
  })
}

///|
async test "Read logs" {
  in_session("Read logs", session => {
    let request = shell("echo ready; echo warn >&2; sleep 60").with_wait(
      @tc.WaitStrategy::log_message("ready"),
    )
    @runtime.with_container(session, request, container => {
      let logs = container.logs()
      assert_true(logs.stdout_text().contains("ready"))
      assert_true(logs.stderr_text().contains("warn"))
    })
  })
}

///|
async test "Copy after start" {
  in_session("Copy after start", session => {
    @runtime.with_container(session, shell("sleep 60"), container => {
      container.copy_file(
        @tc.ContainerFile(
          @tc.ContainerPath("/tmp/greeting.txt"),
          b"hello",
          mode=@tc.FileMode(0o644),
        ),
      )
      let result = container.exec(@tc.CommandLine(["cat", "/tmp/greeting.txt"]))
      assert_eq(result.stdout, "hello")
      let mode = container.exec(
        @tc.CommandLine(["stat", "-c", "%a", "/tmp/greeting.txt"]),
      )
      assert_eq(mode.stdout.trim(), "644")
    })
  })
}

///|
async test "Use after stop" {
  in_session("Use after stop", session => {
    let container = @runtime.Container::start(session, shell("sleep 60"))
    container.stop()
    assert_false(container_exists(session.client(), container.id()))
    let result : Result[@engine.StreamOutput, Error] = Ok(container.logs()) catch {
      e => Err(e)
    }
    assert_true(result is Err(@runtime.ContainerRemoved(_)))
    // A second stop does nothing.
    container.stop()
  })
}

///|
priv suberror BodyFailed

///|
async test "Test fails" {
  in_session("Test fails", session => {
    let mut id = ""
    let result : Result[Unit, Error] = Ok(
      @runtime.with_container(session, shell("sleep 60"), container => {
        id = container.id()
        raise BodyFailed
      }),
    ) catch {
      e => Err(e)
    }
    assert_true(result is Err(BodyFailed))
    assert_false(container_exists(session.client(), id))
  })
}

///|
async test "Container already gone" {
  in_session("Container already gone", session => {
    @runtime.with_container(session, shell("sleep 60"), container => {
      let removed = session
        .client()
        .send(@engine.container_remove(container.id()))
      assert_eq(removed.status(), 204)
    })
  })
}

///|
async test "Image does not exist" {
  in_session("Image does not exist", session => {
    let request = @tc.ContainerRequest::from_image("acme/does-not-exist:1")
    let result : Result[@runtime.Container, Error] = Ok(
      @runtime.Container::start(session, request),
    ) catch {
      e => Err(e)
    }
    guard result is Err(@runtime.StartFailed(image~, step~, message~, ..)) else {
      fail("expected a pull error")
    }
    assert_eq(image, "acme/does-not-exist:1")
    assert_eq(step, Pull)
    assert_true(message.contains("acme/does-not-exist"), msg=message)
  })
}

///|
async test "Container exits during wait" {
  in_session("Container exits during wait", session => {
    let request = shell("echo boom; exit 1").with_wait(
      @tc.WaitStrategy::log_message("never printed"),
    )
    let result : Result[@runtime.Container, Error] = Ok(
      @runtime.Container::start(session, request),
    ) catch {
      e => Err(e)
    }
    guard result is Err(@runtime.NotReady(exit_code~, logs~, strategy~, ..)) else {
      fail("expected a not-ready error")
    }
    assert_eq(exit_code, Some(1))
    assert_true(logs.contains("boom"))
    assert_true(strategy.contains("never printed"), msg=strategy)
    let leftovers = session
      .client()
      .send({
        verb: Get,
        target: "/\{@engine.api_version}/containers/json?all=true&filters=%7B%22label%22%3A%5B%22org.testcontainers.session-id%3D\{session.id()}%22%5D%7D",
        body: None,
        content_type: None,
      })
    assert_eq(leftovers.text().trim(), "[]")
  })
}

///|
async test "after_start hook" {
  in_session("after_start hook", session => {
    let request = shell("sleep 60")
    let hook = async fn(container : @runtime.Container) {
      container.copy_file(
        @tc.ContainerFile(@tc.ContainerPath("/tmp/hook.txt"), b"ran"),
      )
    }
    @runtime.with_container(
      session,
      request,
      container => {
        let result = container.exec(@tc.CommandLine(["cat", "/tmp/hook.txt"]))
        assert_eq(result.stdout, "ran")
      },
      after_start=hook,
    )
  })
}
