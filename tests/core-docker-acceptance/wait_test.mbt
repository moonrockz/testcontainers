///|
/// Starts `request` and gives the time that the start took, in milliseconds, with the container.
async fn timed_start(
  session : @runtime.Session,
  request : @tc.ContainerRequest,
) -> (@runtime.Container, Int32) {
  let started = @async.now()
  let container = @runtime.Container::start(session, request)
  (container, (@async.now() - started).to_int())
}

///|
/// Starts `request`, which must fail, and gives the error and the time until the failure.
async fn failed_start(
  session : @runtime.Session,
  request : @tc.ContainerRequest,
) -> (Error, Int32) {
  let started = @async.now()
  let error = try {
    let container = @runtime.Container::start(session, request)
    container.stop()
    fail("the start did not fail")
  } catch {
    e => e
  }
  (error, (@async.now() - started).to_int())
}

///|
/// NGINX that starts after `delay` seconds.
fn late_nginx(delay : Int32) -> @tc.ContainerRequest raise {
  @tc.ContainerRequest::from_image(nginx)
  .with_exposed_port_text("80")
  .with_command(
    @tc.CommandLine(["sh", "-c", "sleep \{delay}; exec nginx -g 'daemon off;'"]),
  )
}

///|
async test "Port opens late" {
  in_session("Port opens late", session => {
    let request = late_nginx(3).with_wait(
      @tc.WaitStrategy::listening_port(@tc.ExposedPort::parse("80")),
    )
    let (container, elapsed) = timed_start(session, request)
    defer @async.protect_from_cancel(() => container.stop() catch { _ => () })
    assert_true(elapsed >= 2900, msg="ready after \{elapsed} ms")
  })
}

///|
async test "Default wait" {
  in_session("Default wait", session => {
    let (container, elapsed) = timed_start(session, late_nginx(2))
    defer @async.protect_from_cancel(() => container.stop() catch { _ => () })
    assert_true(elapsed >= 1900, msg="ready after \{elapsed} ms")
  })
}

///|
async test "Second occurrence" {
  in_session("Second occurrence", session => {
    let request = shell("echo 'ready to accept connections'; sleep 60").with_wait(
      @tc.WaitStrategy::log_message(
        "ready to accept connections",
        times=2,
        timeout=@tc.Duration::seconds(3),
      ),
    )
    let (error, elapsed) = failed_start(session, request)
    guard error is @runtime.NotReady(strategy~, exit_code~, ..) else {
      fail("expected a not-ready error, got \{error}")
    }
    assert_eq(strategy, "log message \"ready to accept connections\" 2 times")
    assert_eq(exit_code, None)
    assert_true(elapsed >= 2900, msg="failed after \{elapsed} ms")
  })
}

///|
/// An NGINX configuration that answers 503 until the file `/tmp/ready` exists.
let not_ready_config : String =
  #|server {
  #|  listen 80;
  #|  location / {
  #|    if (!-f /tmp/ready) { return 503; }
  #|    return 200 "ok";
  #|  }
  #|}

///|
async test "Not ready status" {
  in_session("Not ready status", session => {
    let request = @tc.ContainerRequest::from_image(nginx)
      .with_exposed_port_text("80")
      .with_file(
        @tc.ContainerFile(
          @tc.ContainerPath("/etc/nginx/conf.d/default.conf"),
          @utf8.encode(not_ready_config),
        ),
      )
      .with_command(
        @tc.CommandLine([
          "sh", "-c", "(sleep 2; touch /tmp/ready) & exec nginx -g 'daemon off;'",
        ]),
      )
      .with_wait(
        @tc.WaitStrategy::http(@tc.HttpPath("/"), @tc.ExposedPort::parse("80")),
      )
    let (container, elapsed) = timed_start(session, request)
    defer @async.protect_from_cancel(() => container.stop() catch { _ => () })
    assert_true(elapsed >= 1900, msg="ready after \{elapsed} ms")
  })
}

///|
async test "Becomes healthy" {
  in_session("Becomes healthy", session => {
    let request = shell("sleep 2; touch /tmp/healthy; sleep 60")
      .with_health_probe(
        @tc.HealthProbe(
          @tc.CommandLine(["test", "-f", "/tmp/healthy"]),
          interval=@tc.Duration(200),
        ),
      )
      .with_wait(@tc.WaitStrategy::health_check())
    let (container, elapsed) = timed_start(session, request)
    defer @async.protect_from_cancel(() => container.stop() catch { _ => () })
    assert_true(elapsed >= 1900, msg="ready after \{elapsed} ms")
  })
}

///|
async test "No health check" {
  in_session("No health check", session => {
    let request = shell("sleep 60").with_wait(@tc.WaitStrategy::health_check())
    let (error, _) = failed_start(session, request)
    guard error is @runtime.NoHealthCheck(image~) else {
      fail("expected a no-health-check error, got \{error}")
    }
    assert_eq(image, alpine)
  })
}

///|
async test "Command fails first" {
  in_session("Command fails first", session => {
    let counter = "n=$(cat /tmp/n 2>/dev/null || echo 0); n=$((n + 1)); echo $n > /tmp/n; [ $n -ge 3 ]"
    let request = shell("sleep 60").with_wait(
      @tc.WaitStrategy::command(@tc.CommandLine(["sh", "-c", counter])),
    )
    @runtime.with_container(session, request, container => {
      let runs = container.exec(@tc.CommandLine(["cat", "/tmp/n"]))
      assert_eq(runs.stdout.trim(), "3")
    })
  })
}

///|
async test "One part is not ready" {
  in_session("One part is not ready", session => {
    let request = @tc.ContainerRequest::from_image(nginx)
      .with_exposed_port_text("80")
      .with_wait(
        @tc.WaitStrategy::all_of(
          [
            @tc.WaitStrategy::listening_port(@tc.ExposedPort::parse("80")),
            @tc.WaitStrategy::log_message("never printed"),
          ],
          timeout=@tc.Duration::seconds(3),
        ),
      )
    let (error, elapsed) = failed_start(session, request)
    guard error is @runtime.NotReady(strategy~, ..) else {
      fail("expected a not-ready error, got \{error}")
    }
    assert_eq(strategy, "log message \"never printed\"")
    assert_true(elapsed >= 2900, msg="failed after \{elapsed} ms")
  })
}

///|
async test "Timeout" {
  in_session("Timeout", session => {
    let request = shell("sleep 60").with_wait(
      @tc.WaitStrategy::log_message(
        "never printed",
        timeout=@tc.Duration::seconds(2),
      ),
    )
    let (error, elapsed) = failed_start(session, request)
    guard error is @runtime.NotReady(strategy~, elapsed_ms~, ..) else {
      fail("expected a not-ready error, got \{error}")
    }
    assert_eq(strategy, "log message \"never printed\"")
    assert_true(elapsed_ms >= 2000, msg="elapsed \{elapsed_ms} ms")
    assert_true(
      elapsed >= 1900 && elapsed < 10000,
      msg="failed after \{elapsed} ms",
    )
  })
}

///|
async test "Command that does not end" {
  in_session("Command that does not end", session => {
    // The probe command runs longer than the whole timeout. The start must still end at the timeout.
    let request = shell("sleep 60").with_wait(
      @tc.WaitStrategy::command(
        @tc.CommandLine(["sleep", "300"]),
        timeout=@tc.Duration::seconds(2),
      ),
    )
    let (error, elapsed) = failed_start(session, request)
    guard error is @runtime.NotReady(elapsed_ms~, ..) else {
      fail("expected a not-ready error, got \{error}")
    }
    assert_true(elapsed_ms >= 2000, msg="elapsed \{elapsed_ms} ms")
    assert_true(elapsed < 15000, msg="failed after \{elapsed} ms")
  })
}
