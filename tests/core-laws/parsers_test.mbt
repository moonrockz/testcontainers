///|
/// A valid exposed port, valid by construction: the number is 1 to 65535 and the protocol is one of three.
/// Shrinking keeps it valid.
#derive(Debug)
priv struct PortCase {
  number : UInt32
  protocol : UInt32
}

///|
impl @quickcheck.Arbitrary for PortCase with fn arbitrary(size, state) {
  let (number, protocol) : (UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { number: number % 65535, protocol: protocol % 3, }
}

///|
impl @shrink.Shrink for PortCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.number, self.protocol)).map(p => {
    number: p.0 % 65535,
    protocol: p.1 % 3,
  })
}

///|
fn PortCase::text(self : PortCase) -> String {
  let protocol = ["tcp", "udp", "sctp"][self.protocol.reinterpret_as_int()]
  "\{self.number.reinterpret_as_int() + 1}/\{protocol}"
}

///|
test "law: a printed port parses to the same port" {
  @expect.for_all(
    (case : PortCase) => {
      let port = @tc.ExposedPort::parse(case.text())
      @expect.expect(port.to_string(), label=case.text()).to_equal(case.text())
      @expect.expect(
        @tc.ExposedPort::parse(port.to_string()),
        label=case.text(),
      ).to_equal(port)
    },
    count=500,
    max_size=50,
    max_shrinks=100,
    seed=4101,
  )
}

///|
let registries : Array[String] = [
  "ghcr.io", "localhost:5000", "registry.example.com", "localhost",
]

///|
let lower_alnum : String = "abcdefghijklmnopqrstuvwxyz0123456789"

///|
let tag_first : String = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"

///|
let tag_rest : String = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-"

///|
/// A valid image reference, valid by construction from indexes into fixed alphabets: an optional registry,
/// one to three lower-case components and a tag of 1 to 20 characters. Shrinking keeps it valid.
#derive(Debug)
priv struct ImageCase {
  registry : UInt32
  components : Array[UInt32]
  tag : Array[UInt32]
}

///|
impl @quickcheck.Arbitrary for ImageCase with fn arbitrary(size, state) {
  let (registry, components, tag) : (UInt32, Array[UInt32], Array[UInt32]) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  ImageCase::normalize(registry, components, tag)
}

///|
fn ImageCase::normalize(
  registry : UInt32,
  components : Array[UInt32],
  tag : Array[UInt32],
) -> ImageCase {
  let components = if components.is_empty() { [0U] } else { components }
  let components = components[:if components.length() < 3 {
    components.length()
  } else {
    3
  }].to_owned()
  let tag = if tag.is_empty() { [0U] } else { tag }
  let tag = tag[:if tag.length() < 20 { tag.length() } else { 20 }].to_owned()
  { registry: registry % 5, components, tag, }
}

///|
impl @shrink.Shrink for ImageCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.registry, self.components, self.tag)).map(p => {
    ImageCase::normalize(p.0, p.1, p.2)
  })
}

///|
fn pick(alphabet : String, index : UInt32) -> Char {
  let chars : Array[Char] = alphabet.iter().collect()
  chars[(index % chars.length().reinterpret_as_uint()).reinterpret_as_int()]
}

///|
fn ImageCase::text(self : ImageCase) -> String {
  let builder = StringBuilder()
  if self.registry < 4 {
    builder.write_string(registries[self.registry.reinterpret_as_int()])
    builder.write_char('/')
  }
  for i, component in self.components {
    if i > 0 {
      builder.write_char('/')
    }
    // Each component is 1 to 4 characters from the index, so it is never empty.
    for j in 0..<=(component % 4).reinterpret_as_int() {
      builder.write_char(pick(lower_alnum, component + j.reinterpret_as_uint()))
    }
  }
  builder.write_char(':')
  for i, index in self.tag {
    builder.write_char(pick(if i == 0 { tag_first } else { tag_rest }, index))
  }
  builder.to_string()
}

///|
test "law: a printed image reference parses to the same reference" {
  @expect.for_all(
    (case : ImageCase) => {
      let text = case.text()
      let reference = @tc.ImageReference(text)
      @expect.expect_all(s => {
        s.expect(reference.to_string(), label=text).to_equal(text)
        s
        .expect(@tc.ImageReference(reference.to_string()), label=text)
        .to_equal(reference)
      })
    },
    count=500,
    max_size=30,
    max_shrinks=100,
    seed=4102,
  )
}
