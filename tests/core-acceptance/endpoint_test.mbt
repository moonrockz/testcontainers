///|
/// Scenario state for `features/docker-endpoint.feature`.
struct EndpointWorld {
  env : Map[String, String]
  mut properties : String?
  sockets : Array[String]
  mut found : @tc.Discovery?
  mut error : Error?
  mut host : String
}

///|
fn describe(error : Error?) -> String {
  match error {
    Some(error) => error.to_string()
    None => "no error"
  }
}

///|
fn EndpointWorld::new() -> EndpointWorld {
  {
    env: Map([]),
    properties: None,
    sockets: [],
    found: None,
    error: None,
    host: "",
  }
}

///|
impl @moonspec.World for EndpointWorld with fn configure(self, setup) {
  setup.given1("the home folder is {string}", fn(home : String) {
    self.env["HOME"] = home
  })
  setup.given2("the variable {string} is {string}", fn(
    name : String,
    value : String,
  ) {
    self.env[name] = value
  })
  setup.given2("the properties file sets {string} to {string}", fn(
    key : String,
    value : String,
  ) {
    let before = self.properties.unwrap_or("")
    self.properties = Some("\{before}\{key}=\{value}\n")
  })
  setup.given1("the socket {string} exists", fn(path : String) {
    self.sockets.push(path)
  })
  setup.when0("the library looks for a Docker endpoint", fn() {
    let env = self.env
    let sockets = self.sockets
    try {
      self.found = Some(
        @tc.discover_endpoint({
          env: name => env.get(name),
          properties: self.properties,
          exists: path => sockets.contains(path),
        }),
      )
    } catch {
      error => self.error = Some(error)
    }
  })
  setup.then1("the endpoint is {string}", fn(expected : String) raise {
    guard self.found is Some(found) else {
      fail("no endpoint: \{describe(self.error)}")
    }
    @expect.expect(found.endpoint.to_string()).to_equal(expected)
  })
  setup.then1(
    "the library stops with an unsupported-endpoint error that names {string}",
    fn(expected : String) raise {
      guard self.error is Some(@tc.UnsupportedEndpoint(input~, ..)) else {
        fail(
          "expected an unsupported-endpoint error, got \{describe(self.error)}",
        )
      }
      @expect.expect(input).to_equal(expected)
    },
  )
  setup.then1(
    "the library stops with an unsupported-endpoint error that says {string}",
    fn(expected : String) raise {
      guard self.error is Some(@tc.UnsupportedEndpoint(reason~, ..)) else {
        fail(
          "expected an unsupported-endpoint error, got \{describe(self.error)}",
        )
      }
      @expect.expect(reason).to_contain(expected)
    },
  )
  setup.then2(
    "the library stops with an endpoint parse error that names {string} and says {string}",
    fn(name : String, says : String) raise {
      guard self.error is Some(@tc.MalformedEndpoint(input~, reason~)) else {
        fail("expected an endpoint parse error, got \{describe(self.error)}")
      }
      @expect.expect(input).to_equal(name)
      @expect.expect(reason).to_contain(says)
    },
  )
  setup.then1(
    "the library stops with a Docker-not-available error that lists:",
    fn(doc : @moonspec.DocString) raise {
      guard self.error is Some(@tc.NoEndpointFound(tried~)) else {
        fail(
          "expected a Docker-not-available error, got \{describe(self.error)}",
        )
      }
      @expect.expect(tried.join("\n")).to_equal(doc.content)
    },
  )
  setup.when1("the library gives the container host for {string}", fn(
    text : String,
  ) raise {
    let env = self.env
    self.host = @tc.container_host(@tc.Endpoint::parse(text), name => {
      env.get(name)
    })
  })
  setup.then1("the container host is {string}", fn(expected : String) raise {
    @expect.expect(self.host).to_equal(expected)
  })
}

///|
async test "docker endpoint feature" {
  @moonspec.run_or_fail(
    EndpointWorld::new,
    @moonspec.RunOptions([
      @moonspec.FeatureSource::File(
        "core-acceptance/features/docker-endpoint.feature",
      ),
    ]),
  )
  |> ignore
}
