///|
test "valid names" {
  for
    name in [
      "all-minilm",
      "smollm2:135m",
      "hf.co/org/model:Q4_K_M",
      "9b",
      "x".repeat(200),
    ] {
    assert_eq(@ollama.OllamaModel(name).to_string(), name)
  }
}

///|
test "invalid names" {
  for
    name in [
      "bad name",
      "",
      "-model",
      ":tag",
      "/model",
      "a\"b",
      "x".repeat(201),
    ] {
    let result : Result[@ollama.OllamaModel, @ollama.OllamaSettingError] = Ok(
      @ollama.OllamaModel(name),
    ) catch {
      e => Err(e)
    }
    assert_eq(result, Err(InvalidModelName(name)), msg=name)
  }
}

///|
test "latest tag rule" {
  assert_eq(@ollama.OllamaModel("all-minilm").full_name(), "all-minilm:latest")
  assert_eq(@ollama.OllamaModel("smollm2:135m").full_name(), "smollm2:135m")
  assert_eq(
    @ollama.OllamaModel("localhost:5000/model").full_name(),
    "localhost:5000/model:latest",
  )
  assert_eq(
    @ollama.OllamaModel("hf.co/org/model:Q4_K_M").full_name(),
    "hf.co/org/model:Q4_K_M",
  )
}

///|
test "same model twice" {
  let minilm = @ollama.OllamaModel("all-minilm")
  let smollm = @ollama.OllamaModel("smollm2:135m")
  let request = @ollama.OllamaRequest()
    .with_model(minilm)
    .with_models([smollm, minilm, @ollama.OllamaModel("all-minilm:latest")])
  assert_eq(request.models().to_owned().map(m => m.to_string()), [
    "all-minilm", "smollm2:135m",
  ])
  assert_eq(@ollama.OllamaRequest().models().length(), 0)
}

///|
test "container request" {
  let container = @ollama.OllamaRequest().to_container_request()
  assert_eq(container.image().to_string(), @ollama.default_image)
  assert_eq(container.exposed_ports()[0].to_string(), "11434/tcp")
  guard container.effective_wait().unwrap().checks() is [Http(path~, ..)] else {
    fail("expected one HTTP check")
  }
  assert_eq(path.to_string(), "/")
  let request = @ollama.OllamaRequest().with_pull_timeout(
    @tc.Duration::seconds(30),
  )
  assert_true(request.pull_timeout() == @tc.Duration::seconds(30))
  assert_true(
    @ollama.OllamaRequest().pull_timeout() == @ollama.default_pull_timeout(),
  )
}

///|
test "pull body and answers" {
  let model = @ollama.OllamaModel("all-minilm")
  assert_eq(
    @utf8.decode_lossy(@ollama.pull_body(model)),
    "{\"model\":\"all-minilm\",\"stream\":false}",
  )
  @ollama.check_pulled(model, 200, "{\"status\":\"success\"}")
  let missing : Result[Unit, @ollama.OllamaPullError] = Ok(
    @ollama.check_pulled(
      model, 500, "{\"error\":\"pull model manifest: file does not exist\"}",
    ),
  ) catch {
    e => Err(e)
  }
  assert_eq(
    missing,
    Err(
      PullFailed(
        model="all-minilm",
        status=500,
        message="pull model manifest: file does not exist",
      ),
    ),
  )
  let odd : Result[Unit, @ollama.OllamaPullError] = Ok(
    @ollama.check_pulled(model, 200, "not json\n"),
  ) catch {
    e => Err(e)
  }
  assert_eq(
    odd,
    Err(PullFailed(model="all-minilm", status=200, message="not json")),
  )
}

///|
test "URLs" {
  let minilm = @ollama.OllamaModel("all-minilm")
  let connection = @ollama.OllamaConnection("localhost", 49800, [minilm])
  assert_eq(connection.base_url(), "http://localhost:49800")
  assert_eq(connection.openai_url(), "http://localhost:49800/v1")
  assert_eq(connection.host(), "localhost")
  assert_eq(connection.port(), 49800)
  assert_eq(connection.models().to_owned(), [minilm])
  let v6 = @ollama.OllamaConnection("::1", 49800, [])
  assert_eq(v6.base_url(), "http://[::1]:49800")
}

///|
test "connection port rule" {
  for port in [1, 65535] {
    assert_eq(@ollama.OllamaConnection("localhost", port, []).port(), port)
  }
  for port in [0, 65536, -1] {
    let result : Result[@ollama.OllamaConnection, @ollama.OllamaSettingError] = Ok(
      @ollama.OllamaConnection("localhost", port, []),
    ) catch {
      e => Err(e)
    }
    assert_eq(result, Err(InvalidPort(port)), msg=port.to_string())
  }
}

///|
test "connection keeps its models" {
  // The connection copies the models, so a later change to the caller's array does not change it.
  let models = [@ollama.OllamaModel("all-minilm")]
  let connection = @ollama.OllamaConnection("localhost", 49800, models)
  models.push(@ollama.OllamaModel("smollm2:135m"))
  models[0] = @ollama.OllamaModel("other")
  assert_eq(connection.models().length(), 1)
  assert_eq(connection.models()[0].to_string(), "all-minilm")
}
