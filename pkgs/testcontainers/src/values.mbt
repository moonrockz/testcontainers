///|
/// The transport protocol of an exposed port.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum Protocol {
  Tcp
  Udp
  Sctp
}

///|
/// The protocol as Docker writes it: `tcp`, `udp` or `sctp`.
pub fn Protocol::to_string(self : Protocol) -> String {
  match self {
    Tcp => "tcp"
    Udp => "udp"
    Sctp => "sctp"
  }
}

///|
/// Raised when a port number or port text breaks a rule.
#derive(Eq, Debug)
pub(all) suberror PortError {
  /// The port number is not from 1 to 65535.
  PortOutOfRange(Int32)
  /// The text is not `<number>` or `<number>/<protocol>`.
  MalformedPort(String)
  /// The protocol is not `tcp`, `udp` or `sctp`.
  UnknownProtocol(String)
}

///|
/// A port and protocol inside the container, such as `5432/tcp`.
#derive(Eq, Compare, Hash, Debug)
struct ExposedPort {
  number : Int32
  protocol : Protocol
}

///|
/// Makes an exposed port from a number from 1 to 65535. The default protocol is `tcp`.
pub fn ExposedPort::ExposedPort(
  number : Int32,
  protocol~ : Protocol = Tcp,
) -> ExposedPort raise PortError {
  if number < 1 || number > 65535 {
    raise PortOutOfRange(number)
  }
  { number, protocol, }
}

///|
/// Parses `5432`, `5432/tcp`, `53/udp` or `9/sctp`.
pub fn ExposedPort::parse(text : String) -> ExposedPort raise PortError {
  let (digits, protocol_text) = match text.find("/") {
    Some(at) => (text[:at].to_owned(), Some(text[at + 1:].to_owned()))
    None => (text, None)
  }
  if digits.is_empty() || digits.length() > 5 {
    raise MalformedPort(text)
  }
  let mut number = 0
  for c in digits {
    if c < '0' || c > '9' {
      raise MalformedPort(text)
    }
    number = number * 10 + (c.to_int() - '0'.to_int())
  }
  let protocol = match protocol_text {
    None => Tcp
    Some("tcp") => Tcp
    Some("udp") => Udp
    Some("sctp") => Sctp
    Some(other) => raise UnknownProtocol(other)
  }
  ExposedPort(number, protocol~)
}

///|
/// The port number.
pub fn ExposedPort::number(self : ExposedPort) -> Int32 {
  self.number
}

///|
/// The protocol.
pub fn ExposedPort::protocol(self : ExposedPort) -> Protocol {
  self.protocol
}

///|
/// The port as Docker writes it, such as `5432/tcp`.
pub fn ExposedPort::to_string(self : ExposedPort) -> String {
  "\{self.number}/\{self.protocol.to_string()}"
}

///|
pub impl Show for ExposedPort with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// Raised when an environment variable name breaks a rule.
#derive(Eq, Debug)
pub(all) suberror EnvNameError {
  /// The name is empty, or has `=` or a NUL character.
  InvalidEnvName(String)
}

///|
/// The name of an environment variable: not empty, with no `=` and no NUL character.
#derive(Eq, Compare, Hash, Debug)
struct EnvName {
  text : String
}

///|
pub fn EnvName::EnvName(text : String) -> EnvName raise EnvNameError {
  if text.is_empty() || text.contains("=") || text.contains_char('\u{0}') {
    raise InvalidEnvName(text)
  }
  { text, }
}

///|
pub fn EnvName::to_string(self : EnvName) -> String {
  self.text
}

///|
pub impl Show for EnvName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The label keys that start with this text belong to the library.
pub let reserved_label_prefix : String = "org.testcontainers"

///|
/// Raised when a label key breaks a rule.
#derive(Eq, Debug)
pub(all) suberror LabelKeyError {
  /// The key is empty.
  EmptyLabelKey
  /// The key starts with `org.testcontainers`, which the library owns.
  ReservedLabelKey(String)
}

///|
/// The key of a container label that a caller sets: not empty, and not under `org.testcontainers`.
#derive(Eq, Compare, Hash, Debug)
struct LabelKey {
  text : String
}

///|
pub fn LabelKey::LabelKey(text : String) -> LabelKey raise LabelKeyError {
  if text.is_empty() {
    raise EmptyLabelKey
  }
  if text.has_prefix(reserved_label_prefix) {
    raise ReservedLabelKey(text)
  }
  { text, }
}

///|
pub fn LabelKey::to_string(self : LabelKey) -> String {
  self.text
}

///|
/// Raised when a container path breaks a rule.
#derive(Eq, Debug)
pub(all) suberror ContainerPathError {
  /// The path is not absolute, ends with `/`, has an empty, `.` or `..` segment, or has a NUL character.
  InvalidContainerPath(String)
}

///|
/// The absolute path of a file in a container, such as `/docker-entrypoint-initdb.d/init.sql`.
#derive(Eq, Compare, Hash, Debug)
struct ContainerPath {
  text : String
}

///|
pub fn ContainerPath::ContainerPath(
  text : String,
) -> ContainerPath raise ContainerPathError {
  if !text.has_prefix("/") || text.length() < 2 || text.contains_char('\u{0}') {
    raise InvalidContainerPath(text)
  }
  for segment in text[1:].split("/") {
    if segment.is_empty() || segment == "." || segment == ".." {
      raise InvalidContainerPath(text)
    }
  }
  { text, }
}

///|
pub fn ContainerPath::to_string(self : ContainerPath) -> String {
  self.text
}

///|
pub impl Show for ContainerPath with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Raised when a file mode breaks a rule.
#derive(Eq, Debug)
pub(all) suberror FileModeError {
  /// The mode is not from 0 to 0o7777.
  FileModeOutOfRange(Int32)
}

///|
/// The permission bits of a file, from 0 to 0o7777, such as `0o644`.
#derive(Eq, Debug)
struct FileMode {
  bits : Int32
}

///|
pub fn FileMode::FileMode(bits : Int32) -> FileMode raise FileModeError {
  if bits < 0 || bits > 0o7777 {
    raise FileModeOutOfRange(bits)
  }
  { bits, }
}

///|
/// The mode `0o644`: the owner reads and writes, the others read.
pub fn FileMode::regular() -> FileMode {
  { bits: 0o644, }
}

///|
/// The mode `0o755`: the owner reads, writes and runs, the others read and run.
pub fn FileMode::executable() -> FileMode {
  { bits: 0o755, }
}

///|
pub fn FileMode::bits(self : FileMode) -> Int32 {
  self.bits
}

///|
/// Raised when a network alias breaks a rule.
#derive(Eq, Debug)
pub(all) suberror NetworkAliasError {
  /// The alias is not a DNS label of 1 to 63 letters, digits and hyphens that does not start or end with a hyphen.
  InvalidNetworkAlias(String)
}

///|
/// A name by which other containers on a network reach a container: a DNS label.
#derive(Eq, Compare, Hash, Debug)
struct NetworkAlias {
  text : String
}

///|
pub fn NetworkAlias::NetworkAlias(
  text : String,
) -> NetworkAlias raise NetworkAliasError {
  let cs = chars(text)
  if cs.is_empty() ||
    cs.length() > 63 ||
    cs[0] == '-' ||
    cs[cs.length() - 1] == '-' {
    raise InvalidNetworkAlias(text)
  }
  for c in cs {
    if !(is_alpha(c) || is_digit(c) || c == '-') {
      raise InvalidNetworkAlias(text)
    }
  }
  { text, }
}

///|
pub fn NetworkAlias::to_string(self : NetworkAlias) -> String {
  self.text
}

///|
pub impl Show for NetworkAlias with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Raised when a network name breaks a rule.
#derive(Eq, Debug)
pub(all) suberror NetworkNameError {
  /// The name does not start with a letter or digit, or has a character other than letters, digits, `_`, `.` and `-`.
  InvalidNetworkName(String)
}

///|
/// The name of a Docker network.
#derive(Eq, Compare, Hash, Debug)
struct NetworkName {
  text : String
}

///|
pub fn NetworkName::NetworkName(
  text : String,
) -> NetworkName raise NetworkNameError {
  let cs = chars(text)
  if cs.is_empty() || !(is_alpha(cs[0]) || is_digit(cs[0])) {
    raise InvalidNetworkName(text)
  }
  for c in cs {
    if !(is_alpha(c) || is_digit(c) || c == '_' || c == '.' || c == '-') {
      raise InvalidNetworkName(text)
    }
  }
  { text, }
}

///|
pub fn NetworkName::to_string(self : NetworkName) -> String {
  self.text
}

///|
pub impl Show for NetworkName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Raised when a duration breaks a rule.
#derive(Eq, Debug)
pub(all) suberror DurationError {
  /// The duration is negative.
  NegativeDuration(Int32)
}

///|
/// A length of time with millisecond precision, not negative.
#derive(Eq, Compare, Hash, Debug)
struct Duration {
  milliseconds : Int32
}

///|
pub fn Duration::Duration(milliseconds : Int32) -> Duration raise DurationError {
  if milliseconds < 0 {
    raise NegativeDuration(milliseconds)
  }
  { milliseconds, }
}

///|
/// A duration of `seconds` seconds.
pub fn Duration::seconds(seconds : Int32) -> Duration raise DurationError {
  if seconds < 0 {
    raise NegativeDuration(seconds)
  }
  { milliseconds: seconds * 1000, }
}

///|
pub fn Duration::milliseconds(self : Duration) -> Int32 {
  self.milliseconds
}

///|
pub impl Show for Duration with fn output(self, logger) {
  logger.write_string("\{self.milliseconds}ms")
}

///|
/// Raised when an HTTP path breaks a rule.
#derive(Eq, Debug)
pub(all) suberror HttpPathError {
  /// The path does not start with `/`, or has a space or a control character.
  InvalidHttpPath(String)
}

///|
/// The path and query of an HTTP request, such as `/health?full=1`.
#derive(Eq, Debug)
struct HttpPath {
  text : String
}

///|
pub fn HttpPath::HttpPath(text : String) -> HttpPath raise HttpPathError {
  if !text.has_prefix("/") {
    raise InvalidHttpPath(text)
  }
  for c in text {
    if c.to_int() <= 0x20 || c.to_int() == 0x7f {
      raise InvalidHttpPath(text)
    }
  }
  { text, }
}

///|
pub fn HttpPath::to_string(self : HttpPath) -> String {
  self.text
}

///|
/// Raised when a command line breaks a rule.
#derive(Eq, Debug)
pub(all) suberror CommandLineError {
  /// The command has no program: the list is empty or its first item is empty.
  EmptyCommandLine
}

///|
/// A program and its arguments, such as `["pg_isready", "-h", "127.0.0.1"]`. The arguments are free text.
#derive(Eq, Debug)
struct CommandLine {
  arguments : Array[String]
}

///|
pub fn CommandLine::CommandLine(
  arguments : ArrayView[String],
) -> CommandLine raise CommandLineError {
  if arguments.is_empty() || arguments[0].is_empty() {
    raise EmptyCommandLine
  }
  { arguments: arguments.to_owned(), }
}

///|
/// The program and its arguments, as a copy.
pub fn CommandLine::arguments(self : CommandLine) -> Array[String] {
  self.arguments.copy()
}

///|
pub impl Show for CommandLine with fn output(self, logger) {
  logger.write_string(self.arguments.join(" "))
}

///|
/// A file to copy into a container: the path, the mode and the content.
#derive(Eq, Debug)
struct ContainerFile {
  path : ContainerPath
  mode : FileMode
  content : Bytes
}

///|
pub fn ContainerFile::ContainerFile(
  path : ContainerPath,
  content : Bytes,
  mode~ : FileMode = FileMode::regular(),
) -> ContainerFile {
  { path, mode, content, }
}

///|
pub fn ContainerFile::path(self : ContainerFile) -> ContainerPath {
  self.path
}

///|
pub fn ContainerFile::mode(self : ContainerFile) -> FileMode {
  self.mode
}

///|
pub fn ContainerFile::content(self : ContainerFile) -> Bytes {
  self.content
}

///|
/// When the library pulls the image of a request.
#derive(Eq, Debug)
pub(all) enum PullPolicy {
  /// Pull only when the Docker Engine does not have the image. This is the default.
  IfMissing
  /// Pull each time.
  Always
}

///|
/// A network that a container joins before it starts, with the aliases by which other containers reach it.
#derive(Eq, Debug)
struct NetworkAttachment {
  network : NetworkName
  aliases : Array[NetworkAlias]
}

///|
pub fn NetworkAttachment::network(self : NetworkAttachment) -> NetworkName {
  self.network
}

///|
pub fn NetworkAttachment::aliases(
  self : NetworkAttachment,
) -> ArrayView[NetworkAlias] {
  self.aliases[:]
}

///|
/// Raised when a health probe has a value out of its range.
#derive(Eq, Debug)
pub(all) suberror HealthProbeError {
  /// The interval is less than 10 milliseconds.
  IntervalTooShort(Int32)
  /// The number of retries is not 1 to 100.
  RetriesOutOfRange(Int32)
}

///|
/// A Docker health check that a request adds: the command, the time between two runs and the number of
/// failed runs before the status is `unhealthy`.
#derive(Eq, Debug)
struct HealthProbe {
  command : CommandLine
  interval : Duration
  retries : Int32
}

///|
/// A health probe. The interval is 1 second and the retries are 3 by default.
pub fn HealthProbe::HealthProbe(
  command : CommandLine,
  interval~ : Duration = { milliseconds: 1000, },
  retries~ : Int32 = 3,
) -> HealthProbe raise HealthProbeError {
  if interval.milliseconds < 10 {
    raise IntervalTooShort(interval.milliseconds)
  }
  if retries < 1 || retries > 100 {
    raise RetriesOutOfRange(retries)
  }
  { command, interval, retries, }
}

///|
pub fn HealthProbe::command(self : HealthProbe) -> CommandLine {
  self.command
}

///|
pub fn HealthProbe::interval(self : HealthProbe) -> Duration {
  self.interval
}

///|
pub fn HealthProbe::retries(self : HealthProbe) -> Int32 {
  self.retries
}
