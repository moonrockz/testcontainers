# moonrockz/testcontainers-ollama

[Ollama](https://ollama.com) module for Testcontainers for MoonBit. It starts an Ollama server, pulls the
models that the test chooses before the test gets the server, and gives the URLs of the native Ollama API
and the OpenAI-compatible API.

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers-ollama` | `OllamaRequest`, `OllamaModel`, `OllamaConnection` | all four |
| `moonrockz/testcontainers-ollama/runtime` | `run`, `with_ollama`, `OllamaContainer` | native |

## Defaults

| Setting | Default |
| --- | --- |
| Image | `ollama/ollama:0.40.21` |
| Port | `11434/tcp` |
| Models | none |
| Pull timeout | 10 minutes for each model |

The image is about 3.5 GB to download and about 6 GB on disk. The server is ready when `GET /` answers
200, which is less than a second after start. Models run on the CPU: the module does not give the
container a GPU.

## Models

Choose the models in code. `with_model` adds one model and `with_models` adds a list. The request keeps
each model once, in the order of its first addition; `all-minilm` and `all-minilm:latest` are the same
model. When the server is ready, the module pulls each model, in order, before it gives the container.

A model name has 1 to 200 letters, digits, `.`, `_`, `-`, `:` or `/` and starts with a letter or a digit.
`OllamaModel` raises `InvalidModelName` for any other name, before a container starts.

When the server refuses a pull, the start fails with `PullFailed`, which names the model and holds the
message of the server. When a pull takes longer than the pull timeout, the start fails with
`PullTimedOut`. `with_pull_timeout` changes the timeout. In both cases the module removes the container.

Small models for tests:

| Model | Use | Download |
| --- | --- | --- |
| `all-minilm` | Embeddings (`POST /api/embed`) | about 46 MB |
| `smollm2:135m` | Text generation (`POST /api/generate`, `POST /api/chat`) | about 271 MB |

Small models on a CPU do not give the same text at each run. Check the shape of an answer, not its text.

## Connection

| Value | Example |
| --- | --- |
| `base_url()` | `http://localhost:49800` |
| `openai_url()` | `http://localhost:49800/v1` |
| `models` | `["all-minilm", "smollm2:135m"]` |

## Use

```mbt check
///|
test "a request with two models" {
  let request = @ollama.OllamaRequest().with_models([
    @ollama.OllamaModel("all-minilm"),
    @ollama.OllamaModel("smollm2:135m"),
  ])
  inspect(request.models().length(), content="2")
  let connection : @ollama.OllamaConnection = {
    host: "localhost",
    port: 49800,
    models: ["all-minilm", "smollm2:135m"],
  }
  inspect(connection.openai_url(), content="http://localhost:49800/v1")
}
```

On native, `with_ollama` starts the server, pulls the models, and removes the container when the body
ends:

```moonbit nocheck
///|
async test "embeddings" {
  @runtime.with_session(session => {
    let request = @ollama.OllamaRequest().with_model(
      @ollama.OllamaModel("all-minilm"),
    )
    @ollama_runtime.with_ollama(session, request, ollama => {
      let connection = ollama.connection()
      let answer = @runtime.http_request(
        connection.host,
        connection.port,
        Post,
        "/api/embed",
        body=b"{\"model\":\"all-minilm\",\"input\":\"hello\"}",
        content_type="application/json",
      )
      ...
    })
  })
}
```
