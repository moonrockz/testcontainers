///|
fn ms(value : Int32) -> @testcontainers.Duration raise {
  @testcontainers.Duration(value)
}

///|
test "listening port is satisfied by an open port only" {
  let check = @testcontainers.WaitStrategy::listening_port(
      @testcontainers.ExposedPort::parse("8080"),
    ).checks()[0]
  assert_eq(check.evaluate(PortOpen(true)), Satisfied)
  assert_eq(check.evaluate(PortOpen(false)), Unsatisfied)
  assert_eq(check.evaluate(LogText("x")), Unsatisfied)
}

///|
test "log message counts occurrences" {
  let strategy = @testcontainers.WaitStrategy::log_message(
    "ready to accept connections",
    times=2,
  )
  let check = strategy.checks()[0]
  let once = "ready to accept connections\n"
  assert_eq(check.evaluate(LogText(once)), Unsatisfied)
  assert_eq(check.evaluate(LogText(once + once)), Satisfied)
  assert_true(
    (Ok(@testcontainers.WaitStrategy::log_message("x", times=0)) catch {
      e => Err(e)
    })
    is Err(LogTimesOutOfRange(0)),
  )
  assert_true(
    (Ok(@testcontainers.WaitStrategy::log_message("x", times=1)) catch {
      e => Err(e)
    })
    is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.WaitStrategy::log_message("")) catch { e => Err(e) })
    is Err(EmptyLogText),
  )
}

///|
test "HTTP accepted statuses" {
  let strategy = @testcontainers.WaitStrategy::http(
    @testcontainers.HttpPath("/"),
    @testcontainers.ExposedPort::parse("80"),
  )
  let check = strategy.checks()[0]
  assert_eq(check.evaluate(HttpStatus(Some(503))), Unsatisfied)
  assert_eq(check.evaluate(HttpStatus(Some(200))), Satisfied)
  assert_eq(check.evaluate(HttpStatus(None)), Unsatisfied)
  let any = @testcontainers.AcceptedStatus::any()
  assert_true(any.contains(404))
  assert_true(
    (Ok(@testcontainers.AcceptedStatus(99, 200)) catch { e => Err(e) })
    is Err(_),
  )
  assert_true(
    (Ok(@testcontainers.AcceptedStatus(100, 599)) catch { e => Err(e) })
    is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.AcceptedStatus(300, 200)) catch { e => Err(e) })
    is Err(_),
  )
}

///|
test "health check: healthy, starting and no health check" {
  let check = @testcontainers.WaitStrategy::health_check().checks()[0]
  assert_eq(check.evaluate(Health(Healthy)), Satisfied)
  assert_eq(check.evaluate(Health(Starting)), Unsatisfied)
  assert_true(check.evaluate(Health(NoHealthCheck)) is Impossible(_))
}

///|
test "command success" {
  let check = @testcontainers.WaitStrategy::command(
      @testcontainers.CommandLine(["pg_isready"]),
    ).checks()[0]
  assert_eq(check.evaluate(CommandExit(1)), Unsatisfied)
  assert_eq(check.evaluate(CommandExit(0)), Satisfied)
}

///|
test "all of: ready only when each check is satisfied" {
  let port = @testcontainers.WaitStrategy::listening_port(
    @testcontainers.ExposedPort::parse("80"),
  )
  let log = @testcontainers.WaitStrategy::log_message("ready")
  let all = @testcontainers.WaitStrategy::all_of([port, log], timeout=ms(2000))
  assert_eq(all.checks().length(), 2)
  assert_eq(all.timeout().milliseconds(), 2000)
  assert_eq(all.decide([Satisfied, Unsatisfied], ms(10), None), KeepWaiting)
  assert_eq(all.decide([Satisfied, Satisfied], ms(10), None), Ready)
  assert_eq(all.decide([Satisfied, Unsatisfied], ms(2000), None), TimedOut)
  assert_true(
    (Ok(@testcontainers.WaitStrategy::all_of([])) catch { e => Err(e) })
    is Err(EmptyAllOf),
  )
}

///|
test "timeout and exit" {
  let log = @testcontainers.WaitStrategy::log_message("x", timeout=ms(2000))
  assert_eq(log.decide([Unsatisfied], ms(1999), None), KeepWaiting)
  assert_eq(log.decide([Unsatisfied], ms(2000), None), TimedOut)
  assert_eq(log.decide([Unsatisfied], ms(5), Some(1)), Exited(1))
  // A satisfied check wins over an exit that the same poll saw.
  assert_eq(log.decide([Satisfied], ms(5), Some(0)), Ready)
  assert_eq(
    log.decide([Impossible("no health check")], ms(5), None),
    CannotSucceed("no health check"),
  )
}

///|
test "default timeout is 60 seconds" {
  let strategy = @testcontainers.WaitStrategy::health_check()
  assert_eq(strategy.timeout().milliseconds(), 60000)
  assert_eq(strategy.poll_interval().milliseconds(), 100)
  assert_eq(strategy.with_timeout(ms(5)).timeout().milliseconds(), 5)
}

///|
test "check descriptions" {
  let log = @testcontainers.WaitStrategy::log_message("ready", times=2)
  assert_eq(log.checks()[0].describe(), "log message \"ready\" 2 times")
}
