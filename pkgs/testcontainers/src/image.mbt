///|
/// Raised when the text of an image reference breaks a rule.
#derive(Eq, Debug)
pub(all) suberror ImageReferenceError {
  /// The text is empty.
  EmptyImageReference
  /// A repository name has upper-case letters. Docker repository names are lower case.
  UpperCaseRepository(String)
  /// A registry host, a repository component or the whole name has a character or a form that is not allowed.
  InvalidImageName(String)
  /// The tag is empty, longer than 128 characters or has a character that is not allowed.
  InvalidTag(input~ : String, tag~ : String)
  /// The digest is not `<algorithm>:<hexadecimal>`, or a `sha256` digest does not have 64 hexadecimal digits.
  InvalidDigest(input~ : String, digest~ : String)
}

///|
/// An image reference: an optional registry, a repository and a tag or a digest, such as
/// `ghcr.io/acme/app:1.2`. When the text gives no tag and no digest, the tag is `latest`.
#derive(Eq, Debug)
struct ImageReference {
  registry : String?
  repository : String
  tag : String?
  digest : String?
}

///|
fn is_lower_alnum(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn is_alpha(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
}

///|
fn chars(text : StringView) -> Array[Char] {
  text.iter().collect()
}

///|
/// Whether `component` is `[a-z0-9]+` with single `.`, single or double `_`, or runs of `-` between parts.
fn is_path_component(component : String) -> Bool {
  let cs = chars(component)
  if cs.is_empty() ||
    !is_lower_alnum(cs[0]) ||
    !is_lower_alnum(cs[cs.length() - 1]) {
    return false
  }
  let mut i = 0
  while i < cs.length() {
    let c = cs[i]
    if is_lower_alnum(c) {
      i += 1
      continue
    }
    // A separator: `.`, `_`, `__` or one or more `-`, always followed by an alphanumeric character.
    let start = i
    if c == '.' {
      i += 1
    } else if c == '_' {
      i += 1
      if i < cs.length() && cs[i] == '_' {
        i += 1
      }
    } else if c == '-' {
      while i < cs.length() && cs[i] == '-' {
        i += 1
      }
    } else {
      return false
    }
    if i == start || i >= cs.length() || !is_lower_alnum(cs[i]) {
      return false
    }
  }
  true
}

///|
/// Whether `host` is a registry host: letters, digits, `.` and `-`, with an optional `:port`.
fn is_registry_host(host : String) -> Bool {
  let parts : Array[String] = host.split(":").map(p => p.to_owned()).collect()
  if parts.length() > 2 {
    return false
  }
  let name = chars(parts[0])
  if name.is_empty() {
    return false
  }
  for c in name {
    if !(is_alpha(c) || is_digit(c) || c == '.' || c == '-') {
      return false
    }
  }
  if parts.length() == 2 {
    let port = chars(parts[1])
    if port.is_empty() || port.length() > 5 {
      return false
    }
    for c in port {
      if !is_digit(c) {
        return false
      }
    }
  }
  true
}

///|
fn is_tag(tag : String) -> Bool {
  let cs = chars(tag)
  if cs.is_empty() || cs.length() > 128 {
    return false
  }
  for i, c in cs {
    let word = is_alpha(c) || is_digit(c) || c == '_'
    if i == 0 && !word {
      return false
    }
    if !(word || c == '.' || c == '-') {
      return false
    }
  }
  true
}

///|
fn is_digest(digest : String) -> Bool {
  guard digest.find(":") is Some(at) else { return false }
  let algorithm = chars(digest[:at])
  let hex = chars(digest[at + 1:])
  if algorithm.is_empty() || hex.length() < 32 {
    return false
  }
  for c in algorithm {
    if !(is_lower_alnum(c) || c == '+' || c == '.' || c == '_' || c == '-') {
      return false
    }
  }
  for c in hex {
    if !(is_digit(c) || (c >= 'a' && c <= 'f')) {
      return false
    }
  }
  if digest[:at] == "sha256" && hex.length() != 64 {
    return false
  }
  true
}

///|
/// Parses an image reference such as `nginx`, `postgres:18-alpine`, `ghcr.io/acme/app:1.2` or
/// `postgres@sha256:<64 hexadecimal digits>`.
///
/// The first path component is the registry when the name has more than one component and the first one
/// has a `.` or a `:`, or is `localhost`. Repository components must be lower case.
pub fn ImageReference::ImageReference(
  text : String,
) -> ImageReference raise ImageReferenceError {
  if text.is_empty() {
    raise EmptyImageReference
  }
  let (name_and_tag, digest) = match text.find("@") {
    Some(at) => (text[:at].to_owned(), Some(text[at + 1:].to_owned()))
    None => (text, None)
  }
  if digest is Some(d) && !is_digest(d) {
    raise InvalidDigest(input=text, digest=d)
  }
  let last_slash = match name_and_tag.rev_find("/") {
    Some(at) => at
    None => -1
  }
  let (name, tag) = match name_and_tag.rev_find(":") {
    Some(at) if at > last_slash =>
      (name_and_tag[:at].to_owned(), Some(name_and_tag[at + 1:].to_owned()))
    _ => (name_and_tag, None)
  }
  if tag is Some(t) && !is_tag(t) {
    raise InvalidTag(input=text, tag=t)
  }
  let components : Array[String] = name
    .split("/")
    .map(p => p.to_owned())
    .collect()
  let first = components[0]
  let has_registry = components.length() > 1 &&
    (first.contains(".") || first.contains(":") || first == "localhost")
  let registry = if has_registry { Some(first) } else { None }
  if registry is Some(host) && !is_registry_host(host) {
    raise InvalidImageName(text)
  }
  let path = if has_registry { components[1:].to_owned() } else { components }
  for component in path {
    if !is_path_component(component) {
      if component.to_lower() != component &&
        is_path_component(component.to_lower()) {
        raise UpperCaseRepository(text)
      }
      raise InvalidImageName(text)
    }
  }
  let tag = if tag is None && digest is None { Some("latest") } else { tag }
  { registry, repository: path.join("/"), tag, digest, }
}

///|
/// The registry host, with its port when the text gave one, such as `ghcr.io` or `localhost:5000`.
pub fn ImageReference::registry(self : ImageReference) -> String? {
  self.registry
}

///|
/// The repository path without the registry, such as `acme/app`.
pub fn ImageReference::repository(self : ImageReference) -> String {
  self.repository
}

///|
/// The tag. It is `latest` when the text gave no tag and no digest, and `None` when the text gave only a digest.
pub fn ImageReference::tag(self : ImageReference) -> String? {
  self.tag
}

///|
/// The digest, such as `sha256:…`, when the text gave one.
pub fn ImageReference::digest(self : ImageReference) -> String? {
  self.digest
}

///|
/// The name without tag and digest, with the registry: the `fromImage` value of an image pull.
pub fn ImageReference::name(self : ImageReference) -> String {
  match self.registry {
    Some(host) => "\{host}/\{self.repository}"
    None => self.repository
  }
}

///|
/// The digest or, when there is no digest, the tag: the `tag` value of an image pull. A digest pins the
/// image, so a reference with a tag and a digest pulls the digest; the tag can have moved.
pub fn ImageReference::version(self : ImageReference) -> String {
  match (self.tag, self.digest) {
    (_, Some(digest)) => digest
    (Some(tag), None) => tag
    (None, None) => "latest"
  }
}

///|
/// The reference in its full form, such as `postgres:18-alpine` or `ghcr.io/acme/app:1.2@sha256:…`.
pub fn ImageReference::to_string(self : ImageReference) -> String {
  let tag = match self.tag {
    Some(t) => ":\{t}"
    None => ""
  }
  let digest = match self.digest {
    Some(d) => "@\{d}"
    None => ""
  }
  "\{self.name()}\{tag}\{digest}"
}

///|
pub impl Show for ImageReference with fn output(self, logger) {
  logger.write_string(self.to_string())
}
