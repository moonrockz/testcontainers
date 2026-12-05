///|
/// Raised when a wait strategy breaks a rule.
#derive(Eq, Debug)
pub(all) suberror WaitStrategyError {
  /// The log text to wait for is empty.
  EmptyLogText
  /// The number of times a log text must appear is less than 1.
  LogTimesOutOfRange(Int32)
  /// An all-of strategy has no strategies.
  EmptyAllOf
  /// The accepted HTTP status range is not inside 100 to 599, or its low end is above its high end.
  InvalidStatusRange(low~ : Int32, high~ : Int32)
}

///|
/// The HTTP status codes that an HTTP wait strategy accepts: a range inside 100 to 599.
#derive(Eq, Debug)
struct AcceptedStatus {
  low : Int32
  high : Int32
}

///|
pub fn AcceptedStatus::AcceptedStatus(
  low : Int32,
  high : Int32,
) -> AcceptedStatus raise WaitStrategyError {
  if low < 100 || high > 599 || low > high {
    raise InvalidStatusRange(low~, high~)
  }
  { low, high, }
}

///|
/// The status codes 200 to 299.
pub fn AcceptedStatus::success() -> AcceptedStatus {
  { low: 200, high: 299, }
}

///|
/// Any status code from 100 to 599.
pub fn AcceptedStatus::any() -> AcceptedStatus {
  { low: 100, high: 599, }
}

///|
pub fn AcceptedStatus::contains(self : AcceptedStatus, code : Int32) -> Bool {
  code >= self.low && code <= self.high
}

///|
/// One readiness check of a wait strategy. A check is valid by construction: use the `WaitStrategy`
/// constructors to make one.
#derive(Eq, Debug)
pub enum WaitCheck {
  /// A TCP connection from the test host to the mapped port of the exposed port succeeds.
  ListeningPort(ExposedPort)
  /// The standard output and standard error together contain the text at least `times` times.
  LogMessage(text~ : String, times~ : Int32)
  /// A GET request for the path on the mapped port of the exposed port gives an accepted status.
  Http(path~ : HttpPath, port~ : ExposedPort, accepted~ : AcceptedStatus)
  /// The Docker health status is `healthy`.
  HealthCheck
  /// The command in the container exits with code 0.
  Command(CommandLine)
}

///|
/// A short text that names the check in a not-ready error, such as `log message "ready" 2 times`.
pub fn WaitCheck::describe(self : WaitCheck) -> String {
  match self {
    ListeningPort(port) => "listening port \{port}"
    LogMessage(text~, times~) =>
      if times == 1 {
        "log message \"\{text}\""
      } else {
        "log message \"\{text}\" \{times} times"
      }
    Http(path~, port~, ..) => "HTTP GET \{path.to_string()} on \{port}"
    HealthCheck => "health check"
    Command(command) => "command \"\{command}\""
  }
}

///|
/// The Docker health status of a container.
#derive(Eq, Debug)
pub(all) enum HealthStatus {
  /// The image and the request have no health check.
  NoHealthCheck
  Starting
  Healthy
  Unhealthy
}

///|
/// What a probe saw for one check.
#derive(Eq, Debug)
pub(all) enum Observation {
  /// Whether a TCP connection to the mapped port succeeded.
  PortOpen(Bool)
  /// The standard output and standard error of the container, together.
  LogText(String)
  /// The status of the HTTP response, or `None` when no response came.
  HttpStatus(Int32?)
  /// The Docker health status.
  Health(HealthStatus)
  /// The exit code of the command.
  CommandExit(Int32)
}

///|
/// The result of one check for one observation.
#derive(Eq, Debug)
pub(all) enum CheckResult {
  Satisfied
  Unsatisfied
  /// The check can never succeed, with the reason.
  Impossible(String)
}

///|
/// The number of non-overlapping occurrences of `text` in `logs`.
fn count_occurrences(logs : String, text : String) -> Int32 {
  let mut count = 0
  let mut rest = logs[:]
  while rest.find(text) is Some(at) {
    count += 1
    rest = rest[at + text.length():]
  }
  count
}

///|
/// Decides whether an observation satisfies a check. An observation of another kind does not satisfy it.
pub fn WaitCheck::evaluate(
  self : WaitCheck,
  observation : Observation,
) -> CheckResult {
  match (self, observation) {
    (ListeningPort(_), PortOpen(true)) => Satisfied
    (LogMessage(text~, times~), LogText(logs)) =>
      if count_occurrences(logs, text) >= times {
        Satisfied
      } else {
        Unsatisfied
      }
    (Http(accepted~, ..), HttpStatus(Some(code))) =>
      if accepted.contains(code) {
        Satisfied
      } else {
        Unsatisfied
      }
    (HealthCheck, Health(Healthy)) => Satisfied
    (HealthCheck, Health(NoHealthCheck)) =>
      Impossible("the container has no health check")
    (Command(_), CommandExit(0)) => Satisfied
    _ => Unsatisfied
  }
}

///|
/// The checks of a strategy: one, or several for an all-of strategy.
#derive(Eq, Debug)
enum WaitKind {
  Single(WaitCheck)
  AllOf(Array[WaitCheck])
}

///|
/// The default startup timeout: 60 seconds.
pub fn default_startup_timeout() -> Duration {
  { milliseconds: 60_000, }
}

///|
/// The default poll interval: 100 milliseconds.
pub fn default_poll_interval() -> Duration {
  { milliseconds: 100, }
}

///|
/// A rule that tells when a started container is ready: its checks, a startup timeout and a poll interval.
#derive(Eq, Debug)
struct WaitStrategy {
  kind : WaitKind
  timeout : Duration
  poll_interval : Duration
}

///|
fn WaitStrategy::single(check : WaitCheck, timeout : Duration?) -> WaitStrategy {
  {
    kind: Single(check),
    timeout: timeout.unwrap_or(default_startup_timeout()),
    poll_interval: default_poll_interval(),
  }
}

///|
/// Ready when a TCP connection from the test host to the mapped port of `port` succeeds.
pub fn WaitStrategy::listening_port(
  port : ExposedPort,
  timeout? : Duration,
) -> WaitStrategy {
  WaitStrategy::single(ListeningPort(port), timeout)
}

///|
/// Ready when the standard output and the standard error together contain `text` at least `times` times.
pub fn WaitStrategy::log_message(
  text : String,
  times~ : Int32 = 1,
  timeout? : Duration,
) -> WaitStrategy raise WaitStrategyError {
  if text.is_empty() {
    raise EmptyLogText
  }
  if times < 1 {
    raise LogTimesOutOfRange(times)
  }
  WaitStrategy::single(LogMessage(text~, times~), timeout)
}

///|
/// Ready when a GET request for `path` on the mapped port of `port` gives a status in `accepted`.
/// The default accepted range is 200 to 299.
pub fn WaitStrategy::http(
  path : HttpPath,
  port : ExposedPort,
  accepted~ : AcceptedStatus = AcceptedStatus::success(),
  timeout? : Duration,
) -> WaitStrategy {
  WaitStrategy::single(Http(path~, port~, accepted~), timeout)
}

///|
/// Ready when the Docker health status of the container is `healthy`.
pub fn WaitStrategy::health_check(timeout? : Duration) -> WaitStrategy {
  WaitStrategy::single(HealthCheck, timeout)
}

///|
/// Ready when `command` in the container exits with code 0.
pub fn WaitStrategy::command(
  command : CommandLine,
  timeout? : Duration,
) -> WaitStrategy {
  WaitStrategy::single(Command(command), timeout)
}

///|
/// Ready only when each strategy is ready. The timeout of this strategy applies to all of them together, and
/// their own timeouts are not used.
pub fn WaitStrategy::all_of(
  strategies : ArrayView[WaitStrategy],
  timeout? : Duration,
) -> WaitStrategy raise WaitStrategyError {
  if strategies.is_empty() {
    raise EmptyAllOf
  }
  let checks = []
  for strategy in strategies {
    match strategy.kind {
      Single(check) => checks.push(check)
      AllOf(more) => checks.append(more)
    }
  }
  {
    kind: AllOf(checks),
    timeout: timeout.unwrap_or(default_startup_timeout()),
    poll_interval: default_poll_interval(),
  }
}

///|
/// The same strategy with another startup timeout.
pub fn WaitStrategy::with_timeout(
  self : WaitStrategy,
  timeout : Duration,
) -> WaitStrategy {
  { ..self, timeout, }
}

///|
/// The same strategy with another poll interval.
pub fn WaitStrategy::with_poll_interval(
  self : WaitStrategy,
  interval : Duration,
) -> WaitStrategy {
  { ..self, poll_interval: interval, }
}

///|
/// The checks of the strategy, as a copy.
pub fn WaitStrategy::checks(self : WaitStrategy) -> Array[WaitCheck] {
  match self.kind {
    Single(check) => [check]
    AllOf(checks) => checks.copy()
  }
}

///|
pub fn WaitStrategy::timeout(self : WaitStrategy) -> Duration {
  self.timeout
}

///|
pub fn WaitStrategy::poll_interval(self : WaitStrategy) -> Duration {
  self.poll_interval
}

///|
/// What the wait loop does next.
#derive(Eq, Debug)
pub(all) enum WaitDecision {
  /// Each check is satisfied.
  Ready
  /// Poll again after the poll interval.
  KeepWaiting
  /// The timeout ended first.
  TimedOut
  /// The container exited first, with this exit code.
  Exited(Int32)
  /// A check can never succeed.
  CannotSucceed(String)
}

///|
/// Decides the next step of the wait loop from the results of the checks so far, the elapsed time and the
/// exit code of the container when it exited. Each check counts as satisfied when it was satisfied once.
pub fn WaitStrategy::decide(
  self : WaitStrategy,
  results : ArrayView[CheckResult],
  elapsed : Duration,
  exit_code : Int32?,
) -> WaitDecision {
  for result in results {
    if result is Impossible(reason) {
      return CannotSucceed(reason)
    }
  }
  let checks = self.checks()
  if results.length() == checks.length() &&
    results.iter().all(r => r is Satisfied) {
    return Ready
  }
  if exit_code is Some(code) {
    return Exited(code)
  }
  if elapsed.milliseconds >= self.timeout.milliseconds {
    return TimedOut
  }
  KeepWaiting
}
