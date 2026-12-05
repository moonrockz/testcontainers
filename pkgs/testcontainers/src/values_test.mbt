///|
fn image(
  text : String,
) -> @testcontainers.ImageReference raise @testcontainers.ImageReferenceError {
  @testcontainers.ImageReference(text)
}

///|
test "image reference: short name gets the tag latest" {
  let reference = image("nginx")
  assert_eq(reference.registry(), None)
  assert_eq(reference.repository(), "nginx")
  assert_eq(reference.tag(), Some("latest"))
  assert_eq(reference.to_string(), "nginx:latest")
}

///|
test "image reference: registry, repository and tag" {
  let reference = image("ghcr.io/acme/app:1.2")
  assert_eq(reference.registry(), Some("ghcr.io"))
  assert_eq(reference.repository(), "acme/app")
  assert_eq(reference.tag(), Some("1.2"))
  assert_eq(reference.name(), "ghcr.io/acme/app")
}

///|
test "image reference: registry with a port and localhost" {
  assert_eq(image("localhost:5000/app:dev").registry(), Some("localhost:5000"))
  assert_eq(image("localhost/app").registry(), Some("localhost"))
  // A first component without '.' or ':' is part of the repository.
  assert_eq(image("acme/app").registry(), None)
  assert_eq(image("acme/app").repository(), "acme/app")
}

///|
test "image reference: a tag and a digest pull the digest" {
  let hex = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let reference = image("ghcr.io/acme/app:stable@sha256:\{hex}")
  assert_eq(reference.tag(), Some("stable"))
  assert_eq(reference.version(), "sha256:\{hex}")
  assert_eq(image("postgres:18").version(), "18")
  assert_eq(image("postgres").version(), "latest")
}

///|
test "image reference: digest without a tag" {
  let hex = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let reference = image("postgres@sha256:\{hex}")
  assert_eq(reference.tag(), None)
  assert_eq(reference.digest(), Some("sha256:\{hex}"))
  assert_eq(reference.version(), "sha256:\{hex}")
}

///|
test "image reference: rules on each side of the limit" {
  let hex64 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tag128 = "a" + "b".repeat(127)
  let tag129 = "a" + "b".repeat(128)
  assert_true((Ok(image("a")) catch { e => Err(e) }) is Ok(_))
  assert_true((Ok(image("app:\{tag128}")) catch { e => Err(e) }) is Ok(_))
  assert_true(
    (Ok(image("app:\{tag129}")) catch { e => Err(e) })
    is Err(InvalidTag(tag~, ..)) &&
    tag == tag129,
  )
  assert_true((Ok(image("")) catch { e => Err(e) }) is Err(EmptyImageReference))
  assert_true(
    (Ok(image("Postgres:18")) catch { e => Err(e) })
    is Err(UpperCaseRepository("Postgres:18")),
  )
  assert_true(
    (Ok(image("post gres")) catch { e => Err(e) }) is Err(InvalidImageName(_)),
  )
  assert_true(
    (Ok(image("app:-x")) catch { e => Err(e) }) is Err(InvalidTag(..)),
  )
  assert_true((Ok(image("a__b")) catch { e => Err(e) }) is Ok(_))
  assert_true(
    (Ok(image("a___b")) catch { e => Err(e) }) is Err(InvalidImageName(_)),
  )
  assert_true(
    (Ok(image("a.-b")) catch { e => Err(e) }) is Err(InvalidImageName(_)),
  )
  assert_true((Ok(image("app@sha256:\{hex64}")) catch { e => Err(e) }) is Ok(_))
  assert_true(
    (Ok(image("app@sha256:\{hex64[1:]}")) catch { e => Err(e) })
    is Err(InvalidDigest(..)),
  )
  assert_true(
    (Ok(image("app@sha256:\{hex64.to_upper()}")) catch { e => Err(e) })
    is Err(_),
  )
}

///|
test "exposed port: default protocol and text form" {
  let port = @testcontainers.ExposedPort::parse("5432")
  assert_eq(port.number(), 5432)
  assert_eq(port.protocol(), Tcp)
  assert_eq(port.to_string(), "5432/tcp")
  assert_eq(@testcontainers.ExposedPort::parse("53/udp").to_string(), "53/udp")
  assert_eq(@testcontainers.ExposedPort::parse("9/sctp").protocol(), Sctp)
}

///|
test "exposed port: limits 0, 1, 65535 and 65536" {
  assert_true(
    (Ok(@testcontainers.ExposedPort(0)) catch { e => Err(e) })
    is Err(PortOutOfRange(0)),
  )
  assert_true(
    (Ok(@testcontainers.ExposedPort(1)) catch { e => Err(e) }) is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.ExposedPort(65535)) catch { e => Err(e) }) is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.ExposedPort(65536)) catch { e => Err(e) })
    is Err(PortOutOfRange(65536)),
  )
  assert_true(
    (Ok(@testcontainers.ExposedPort::parse("65536")) catch { e => Err(e) })
    is Err(PortOutOfRange(_)),
  )
  assert_true(
    (Ok(@testcontainers.ExposedPort::parse("53/icmp")) catch { e => Err(e) })
    is Err(UnknownProtocol("icmp")),
  )
  assert_true(
    (Ok(@testcontainers.ExposedPort::parse("")) catch { e => Err(e) })
    is Err(MalformedPort(_)),
  )
  assert_true(
    (Ok(@testcontainers.ExposedPort::parse("80a")) catch { e => Err(e) })
    is Err(MalformedPort(_)),
  )
}

///|
test "environment names and label keys" {
  assert_true((Ok(@testcontainers.EnvName("A")) catch { e => Err(e) }) is Ok(_))
  assert_true(
    (Ok(@testcontainers.EnvName("A=B")) catch { e => Err(e) })
    is Err(InvalidEnvName("A=B")),
  )
  assert_true(
    (Ok(@testcontainers.EnvName("")) catch { e => Err(e) })
    is Err(InvalidEnvName("")),
  )
  assert_true(
    (Ok(@testcontainers.EnvName("A\u{0}")) catch { e => Err(e) }) is Err(_),
  )
  assert_true(
    (Ok(@testcontainers.LabelKey("com.acme.team")) catch { e => Err(e) })
    is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.LabelKey("")) catch { e => Err(e) })
    is Err(EmptyLabelKey),
  )
  assert_true(
    (Ok(@testcontainers.LabelKey("org.testcontainers.session-id")) catch {
      e => Err(e)
    })
    is Err(ReservedLabelKey(_)),
  )
  assert_true(
    (Ok(@testcontainers.LabelKey("org.testcontainers")) catch { e => Err(e) })
    is Err(ReservedLabelKey(_)),
  )
}

///|
test "container paths and file modes" {
  assert_true(
    (Ok(@testcontainers.ContainerPath("/a")) catch { e => Err(e) }) is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.ContainerPath("/a/b.sql")) catch { e => Err(e) })
    is Ok(_),
  )
  for bad in ["", "/", "a", "/a/", "/a//b", "/a/../b", "/./a", "/a\u{0}"] {
    assert_true(
      (Ok(@testcontainers.ContainerPath(bad)) catch { e => Err(e) })
      is Err(InvalidContainerPath(_)),
    )
  }
  assert_true((Ok(@testcontainers.FileMode(0)) catch { e => Err(e) }) is Ok(_))
  assert_true(
    (Ok(@testcontainers.FileMode(0o7777)) catch { e => Err(e) }) is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.FileMode(0o10000)) catch { e => Err(e) })
    is Err(FileModeOutOfRange(_)),
  )
  assert_true(
    (Ok(@testcontainers.FileMode(-1)) catch { e => Err(e) })
    is Err(FileModeOutOfRange(-1)),
  )
  assert_eq(@testcontainers.FileMode::regular().bits(), 0o644)
}

///|
test "network aliases: limits a, 63 characters, 64 characters and -db" {
  let label63 = "a".repeat(63)
  let label64 = "a".repeat(64)
  assert_true(
    (Ok(@testcontainers.NetworkAlias("a")) catch { e => Err(e) }) is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.NetworkAlias(label63)) catch { e => Err(e) }) is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.NetworkAlias(label64)) catch { e => Err(e) })
    is Err(InvalidNetworkAlias(_)),
  )
  assert_true(
    (Ok(@testcontainers.NetworkAlias("-db")) catch { e => Err(e) })
    is Err(InvalidNetworkAlias(_)),
  )
  assert_true(
    (Ok(@testcontainers.NetworkAlias("db-")) catch { e => Err(e) })
    is Err(InvalidNetworkAlias(_)),
  )
  assert_true(
    (Ok(@testcontainers.NetworkAlias("d_b")) catch { e => Err(e) })
    is Err(InvalidNetworkAlias(_)),
  )
  assert_true(
    (Ok(@testcontainers.NetworkAlias("")) catch { e => Err(e) }) is Err(_),
  )
}

///|
test "network names, durations, HTTP paths and command lines" {
  assert_true(
    (Ok(@testcontainers.NetworkName("tc-1_a.b")) catch { e => Err(e) }) is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.NetworkName("-x")) catch { e => Err(e) })
    is Err(InvalidNetworkName(_)),
  )
  assert_true(
    (Ok(@testcontainers.NetworkName("")) catch { e => Err(e) }) is Err(_),
  )
  assert_true((Ok(@testcontainers.Duration(0)) catch { e => Err(e) }) is Ok(_))
  assert_true(
    (Ok(@testcontainers.Duration(-1)) catch { e => Err(e) })
    is Err(NegativeDuration(-1)),
  )
  assert_eq(@testcontainers.Duration::seconds(2).milliseconds(), 2000)
  assert_true(
    (Ok(@testcontainers.HttpPath("/")) catch { e => Err(e) }) is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.HttpPath("health")) catch { e => Err(e) })
    is Err(InvalidHttpPath(_)),
  )
  assert_true(
    (Ok(@testcontainers.HttpPath("/a b")) catch { e => Err(e) })
    is Err(InvalidHttpPath(_)),
  )
  assert_true(
    (Ok(@testcontainers.CommandLine(["true"])) catch { e => Err(e) }) is Ok(_),
  )
  assert_true(
    (Ok(@testcontainers.CommandLine([])) catch { e => Err(e) })
    is Err(EmptyCommandLine),
  )
  assert_true(
    (Ok(@testcontainers.CommandLine(["", "x"])) catch { e => Err(e) })
    is Err(EmptyCommandLine),
  )
}

///|
test "health probe limits" {
  let command = @testcontainers.CommandLine(["pg_isready"])
  let probe = @testcontainers.HealthProbe(command)
  assert_eq(probe.interval().milliseconds(), 1000)
  assert_eq(probe.retries(), 3)
  let fast = @testcontainers.HealthProbe(
    command,
    interval=@testcontainers.Duration(10),
    retries=100,
  )
  assert_eq(fast.retries(), 100)
  for retries in [0, 101] {
    let result : Result[_, @testcontainers.HealthProbeError] = Ok(
      @testcontainers.HealthProbe(command, retries~),
    ) catch {
      e => Err(e)
    }
    assert_eq(result, Err(RetriesOutOfRange(retries)))
  }
  let nine = @testcontainers.Duration(9)
  let short : Result[_, @testcontainers.HealthProbeError] = Ok(
    @testcontainers.HealthProbe(command, interval=nine),
  ) catch {
    e => Err(e)
  }
  assert_eq(short, Err(IntervalTooShort(9)))
  let request = @testcontainers.ContainerRequest::from_image("alpine")
  assert_eq(request.health_probe(), None)
  assert_eq(request.with_health_probe(probe).health_probe(), Some(probe))
}

///|
test "percent encoding" {
  assert_eq(@testcontainers.percent_encode("p@ss/word"), "p%40ss%2Fword")
  assert_eq(@testcontainers.percent_encode("a-b_c.d~e"), "a-b_c.d~e")
  assert_eq(@testcontainers.percent_encode("ü :"), "%C3%BC%20%3A")
}
