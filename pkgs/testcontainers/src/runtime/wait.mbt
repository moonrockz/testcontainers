///|
/// The time that one probe may take, in milliseconds.
let probe_timeout_ms : Int32 = 2000

///|
/// The time that the port probe waits for the connection to close, in milliseconds.
let port_close_check_ms : Int32 = 100

///|
/// Whether a process listens on `host:port`. A connection must succeed and stay open for a short time:
/// Docker Desktop accepts a connection on a mapped port before the process in the container listens, and
/// then closes it at once.
async fn port_open(host : String, port : Int32) -> Bool {
  let open = @async.with_timeout_opt(probe_timeout_ms, () => {
    let tcp = @socket.Tcp::connect_to_host(host, port=port.to_uint16())
    defer tcp.close()
    // A read that ends with end of stream means that the connection closed at once. Data, or no answer in
    // the check time, means that a process holds the connection.
    match @async.with_timeout_opt(port_close_check_ms, () => tcp.read()) {
      Some(None) => false
      Some(Some(_)) | None => true
    }
  }) catch {
    _ => None
  }
  open is Some(true)
}

///|
fn tcp_endpoint(host : String, port : Int32) -> @tc.Endpoint raise {
  let address = if host.contains(":") { "[\{host}]" } else { host }
  @tc.Endpoint::parse("tcp://\{address}:\{port}")
}

///|
/// The status of a GET request to `host:port` for `path`, or `None` when no response arrives.
async fn http_status(host : String, port : Int32, path : String) -> Int32? {
  let status = @async.with_timeout_opt(probe_timeout_ms, () => {
    let response = exchange(tcp_endpoint(host, port), {
      verb: Get,
      target: path,
      body: None,
      content_type: None,
    })
    response.status()
  }) catch {
    _ => None
  }
  status
}

///|
fn health_status(text : String?) -> @tc.HealthStatus {
  match text {
    None => NoHealthCheck
    Some("healthy") => Healthy
    Some("unhealthy") => Unhealthy
    Some(_) => Starting
  }
}

///|
/// Runs the probe of one check and gives its observation. A command probe stops after `remaining_ms`, the
/// time that is left of the strategy timeout, so that a command that does not end cannot hold the start.
async fn observe(
  container : Container,
  check : @tc.WaitCheck,
  inspect : @engine.ContainerInspect,
  remaining_ms~ : Int32,
) -> @tc.Observation {
  let client = container.session.client
  match check {
    ListeningPort(port) =>
      match (Some(container.mapped_port(port)) catch { _ => None }) {
        Some(mapped) => PortOpen(port_open(client.host, mapped))
        None => PortOpen(false)
      }
    LogMessage(..) => {
      let text = try {
        let output = container_logs(client, container.id)
        output.stdout_text() + output.stderr_text()
      } catch {
        _ => ""
      }
      LogText(text)
    }
    Http(path~, port~, ..) =>
      match (Some(container.mapped_port(port)) catch { _ => None }) {
        Some(mapped) =>
          HttpStatus(http_status(client.host, mapped, path.to_string()))
        None => HttpStatus(None)
      }
    HealthCheck => Health(health_status(inspect.health))
    Command(command) => {
      let code = @async.with_timeout_opt(remaining_ms, () => {
        exec_in(client, container.id, command.arguments()).exit_code
      }) catch {
        _ => None
      }
      // No exit code in the time that is left: the next decision sees the timeout.
      CommandExit(code.unwrap_or(-1))
    }
  }
}

///|
/// Polls the checks of `strategy` until the pure decision is not `KeepWaiting`.
async fn wait_until_ready(
  container : Container,
  strategy : @tc.WaitStrategy,
) -> Unit {
  let client = container.session.client
  let image = container.request.image().to_string()
  let checks = strategy.checks()
  let started = @async.now()
  while true {
    let inspect = inspect_container(client, container.id)
    let results = []
    for check in checks {
      let used = (@async.now() - started).to_int()
      let left = strategy.timeout().milliseconds() - used
      let remaining_ms = if left < 1 { 1 } else { left }
      results.push(
        check.evaluate(observe(container, check, inspect, remaining_ms~)),
      )
    }
    let elapsed = (@async.now() - started).to_int()
    let exit_code = if inspect.running { None } else { Some(inspect.exit_code) }
    let pending = []
    for i, check in checks {
      if !(results[i] is Satisfied) {
        pending.push(check.describe())
      }
    }
    match strategy.decide(results, @tc.Duration(elapsed), exit_code) {
      Ready => return
      KeepWaiting => @async.sleep(strategy.poll_interval().milliseconds())
      TimedOut =>
        raise NotReady(
          image~,
          strategy=pending.join(", "),
          elapsed_ms=elapsed,
          exit_code=None,
          reason="the wait strategy did not succeed in \{strategy.timeout().milliseconds()} ms",
          logs=tail_logs(client, container.id),
        )
      Exited(code) =>
        raise NotReady(
          image~,
          strategy=pending.join(", "),
          elapsed_ms=elapsed,
          exit_code=Some(code),
          reason="the container exited with code \{code}",
          logs=tail_logs(client, container.id),
        )
      CannotSucceed(reason) =>
        if checks.iter().any(c => c is HealthCheck) && inspect.health is None {
          raise NoHealthCheck(image~)
        } else {
          raise NotReady(
            image~,
            strategy=pending.join(", "),
            elapsed_ms=elapsed,
            exit_code~,
            reason~,
            logs=tail_logs(client, container.id),
          )
        }
    }
  }
}

///|
/// The wait of a request with no wait strategy and no exposed port: the container runs.
async fn wait_until_running(container : Container) -> Unit {
  let client = container.session.client
  let inspect = inspect_container(client, container.id)
  if !inspect.running && inspect.status != "created" {
    raise NotReady(
      image=container.request.image().to_string(),
      strategy="running",
      elapsed_ms=0,
      exit_code=Some(inspect.exit_code),
      reason="the container exited with code \{inspect.exit_code}",
      logs=tail_logs(client, container.id),
    )
  }
}
