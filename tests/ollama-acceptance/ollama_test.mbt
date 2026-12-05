///|
/// The embedding model of the tests. Change it here to test another model.
let embedding_model : String = "all-minilm"

///|
/// The text generation model of the tests. Change it here to test another model.
let chat_model : String = "smollm2:135m"

///|
/// Runs `body` in a session, or skips when no Docker Engine answers.
async fn in_session(
  name : String,
  body : async (@runtime.Session) -> Unit,
) -> Unit {
  @docker.with_docker(name, client => {
    let session = @runtime.Session::open(client)
    defer @async.protect_from_cancel(() => session.close() catch { _ => () })
    body(session)
  })
}

///|
async fn read_text(path : String) -> String {
  let file = @fs.open(path, mode=ReadOnly)
  defer file.close()
  @utf8.decode_lossy(file.read_all())
}

///|
async test "README names the default image" {
  let module_path = "../pkgs/testcontainers-ollama/README.mbt.md"
  let package_path = "../pkgs/testcontainers-ollama/src/README.mbt.md"
  for path in [module_path, package_path] {
    assert_eq(
      @support.readme_image_mismatch(read_text(path), @ollama.default_image),
      None,
      msg=path,
    )
  }
  // The package README, which `mbt check` compiles, and the module README must stay the same.
  assert_eq(read_text(module_path), read_text(package_path))
}

///|
/// A request to the server, with a JSON body when `body` is given.
async fn api(
  ollama : @ollama_runtime.OllamaContainer,
  verb : @engine.HttpMethod,
  target : String,
  body? : Json,
) -> @engine.HttpResponse {
  let connection = ollama.connection()
  match body {
    Some(json) =>
      @runtime.http_request(
        connection.host(),
        connection.port(),
        verb,
        target,
        body=@utf8.encode(json.stringify()),
        content_type="application/json",
      )
    None =>
      @runtime.http_request(connection.host(), connection.port(), verb, target)
  }
}

///|
fn parse_json(text : String) -> Json? {
  let json = @json.parse(text) catch { _ => return None }
  Some(json)
}

///|
/// The containers of the session, as the raw list answer.
async fn session_containers(session : @runtime.Session) -> String {
  let filter = "{\"label\":[\"org.testcontainers.session-id=\{session.id()}\"]}"
  let listed = session
    .client()
    .send({
      verb: Get,
      target: "/\{@engine.api_version}/containers/json?all=true&filters=\{@engine.query_escape(filter)}",
      body: None,
      content_type: None,
    })
  listed.text().trim().to_owned()
}

///|
/// Starts `request` and gives its error, or fails when the start succeeds.
async fn start_error(
  session : @runtime.Session,
  request : @ollama.OllamaRequest,
) -> Error {
  let result : Result[@ollama_runtime.OllamaContainer, Error] = Ok(
    @ollama_runtime.run(session, request),
  ) catch {
    e => Err(e)
  }
  match result {
    Ok(ollama) => {
      ollama.stop()
      fail("expected the start to fail")
    }
    Err(e) => e
  }
}

///|
async test "Default request" {
  in_session("Default request", session => {
    @ollama_runtime.with_ollama(session, @ollama.OllamaRequest(), ollama => {
      let version = api(ollama, Get, "/api/version")
      assert_eq(version.status(), 200)
      let tag = @ollama.default_image.split(":").last().unwrap().to_owned()
      guard parse_json(version.text()) is Some({ "version": String(v), .. }) else {
        fail("no version in \{version.text()}")
      }
      assert_eq(v, tag)
      let tags = api(ollama, Get, "/api/tags")
      guard parse_json(tags.text()) is Some({ "models": Array(models), .. }) else {
        fail("no model list in \{tags.text()}")
      }
      assert_eq(models.length(), 0)
      assert_eq(ollama.connection().models().length(), 0)
    })
  })
}

///|
/// One container with both test models checks the scenarios Two models, URLs and OpenAI-compatible API,
/// so that each run downloads each model once.
async test "Two models" {
  in_session("Two models", session => {
    let request = @ollama.OllamaRequest().with_models([
      @ollama.OllamaModel(embedding_model),
      @ollama.OllamaModel(chat_model),
    ])
    @ollama_runtime.with_ollama(session, request, ollama => {
      let connection = ollama.connection()
      assert_eq(connection.models().map(m => m.to_string()), [
        embedding_model, chat_model,
      ])
      // Scenario "URLs".
      let base = "http://\{connection.host()}:\{connection.port()}"
      assert_eq(ollama.base_url(), base)
      assert_eq(ollama.openai_url(), base + "/v1")
      // The server lists both models when the container is given.
      let tags = api(ollama, Get, "/api/tags")
      guard parse_json(tags.text()) is Some({ "models": Array(models), .. }) else {
        fail("no model list in \{tags.text()}")
      }
      let names = models.filter_map(m => {
        match m {
          { "name": String(name), .. } => Some(name)
          _ => None
        }
      })
      for model in [embedding_model, chat_model] {
        let full = @ollama.OllamaModel(model).full_name()
        assert_true(names.contains(full), msg="\{full} in \{tags.text()}")
      }
      // Embeddings.
      let embed = api(ollama, Post, "/api/embed", body={
        "model": Json::string(embedding_model),
        "input": "hello",
      })
      assert_eq(embed.status(), 200, msg=embed.text())
      guard parse_json(embed.text())
        is Some({ "embeddings": [Array(vector), ..], .. }) else {
        fail("no embeddings in \{embed.text()}")
      }
      assert_true(vector.length() > 0)
      // Text generation. The text is not the same at each run, so only its presence is checked.
      let generate = api(ollama, Post, "/api/generate", body={
        "model": Json::string(chat_model),
        "prompt": "Say hello",
        "stream": false,
        "options": { "num_predict": 8 },
      })
      assert_eq(generate.status(), 200, msg=generate.text())
      guard parse_json(generate.text())
        is Some({ "response": String(text), .. }) else {
        fail("no response in \{generate.text()}")
      }
      assert_true(text.length() > 0)
      // Scenario "OpenAI-compatible API".
      let openai = api(ollama, Post, "/v1/embeddings", body={
        "model": Json::string(embedding_model),
        "input": "hello",
      })
      assert_eq(openai.status(), 200, msg=openai.text())
    })
  })
}

///|
async test "Model does not exist" {
  in_session("Model does not exist", session => {
    let request = @ollama.OllamaRequest().with_model(
      @ollama.OllamaModel("testcontainers-no-such-model"),
    )
    let error = start_error(session, request)
    guard error is @ollama.PullFailed(model~, message~, ..) else {
      fail("expected a pull error, got \{error}")
    }
    assert_eq(model, "testcontainers-no-such-model")
    assert_true(message.length() > 0)
    assert_eq(session_containers(session), "[]")
  })
}

///|
async test "Server exits during start" {
  in_session("Server exits during start", session => {
    // Alpine has no server, so the container exits before `GET /` answers.
    let request = @ollama.OllamaRequest().with_image(
      @tc.ImageReference("alpine:3.22"),
    )
    let error = start_error(session, request)
    guard error is @runtime.NotReady(exit_code~, ..) else {
      fail("expected a not-ready error, got \{error}")
    }
    assert_eq(exit_code, Some(0))
    assert_eq(session_containers(session), "[]")
  })
}

///|
async test "Image cannot be pulled" {
  in_session("Image cannot be pulled", session => {
    let image = "ollama/ollama:0.0.0-testcontainers-missing"
    let request = @ollama.OllamaRequest().with_image(@tc.ImageReference(image))
    let error = start_error(session, request)
    guard error is @runtime.StartFailed(image=failed, step=Pull, ..) else {
      fail("expected a pull step error, got \{error}")
    }
    assert_eq(failed, image)
    assert_eq(session_containers(session), "[]")
  })
}

///|
async test "Invalid name" {
  in_session("Invalid name", session => {
    let result : Result[@ollama.OllamaModel, @ollama.OllamaSettingError] = Ok(
      @ollama.OllamaModel("bad name"),
    ) catch {
      e => Err(e)
    }
    assert_eq(result, Err(InvalidModelName("bad name")))
    assert_eq(session_containers(session), "[]")
  })
}

///|
async test "Scope ends with an error" {
  in_session("Scope ends with an error", session => {
    let ids = []
    let result : Result[Unit, Error] = Ok(
      @ollama_runtime.with_ollama(session, @ollama.OllamaRequest(), ollama => {
        ids.push(ollama.container().id())
        fail("body error")
      }),
    ) catch {
      e => Err(e)
    }
    guard result is Err(Failure(message)) else {
      fail("expected the body error")
    }
    assert_true(message.contains("body error"))
    assert_eq(ids.length(), 1)
    assert_eq(session_containers(session), "[]")
  })
}
