# Design

## Context

See [proposal.md](proposal.md) for the motivation. This change builds on the core of
`add-core-and-first-modules`: requests, wait strategies, sessions, `Container::start`, and
`@runtime.http_request` with the `headers` argument of `add-artifact-repository-modules`.

Observed behavior of `ollama/ollama:0.40.21`, from a probe on Docker Desktop (macOS, arm64) on
2026-12-05:

| Item | Observed |
| --- | --- |
| Image | 3.47 GB compressed on Docker Hub, 6.26 GB on disk. The image sets `OLLAMA_HOST=0.0.0.0:11434`. |
| Start | `GET /` answers 200 with `Ollama is running` less than 1 s after start. `GET /api/version` gives `{"version":"0.40.21"}`. `GET /api/tags` gives `{"models":[]}`. |
| Pull | `POST /api/pull {"model":"all-minilm","stream":false}` answers 200 with `{"status":"success"}` after 3 s; `smollm2:135m` after 6 s. A name that the registry does not have answers 500 with `{"error":"pull model manifest: file does not exist"}`. |
| Models | `GET /api/tags` lists `all-minilm:latest` (a name without a tag gets `latest`) and `smollm2:135m`. |
| Use | `POST /api/embed` with `all-minilm` gives embeddings. `POST /api/generate` with `smollm2:135m` and `num_predict` 8 gives text in less than 1 s. `POST /v1/embeddings` answers 200. |
| Memory | 464 MiB with both models loaded. |

testcontainers-java (`OllamaContainer`) and testcontainers-go (`modules/ollama`) start the same image,
expose `11434/tcp` and give an endpoint URL. Neither pulls models at start: the user runs
`ollama pull <model>` in the container with exec. Both can commit the container to an image so that a
later run has the models. The Java module also adds a GPU device request when the Docker Engine has
the NVIDIA runtime.

## Goals / Non-Goals

**Goals:**

- One call gives a server that already has the models of the test.
- A pull failure is clear: it names the model and holds the message of the server.

**Non-Goals:**

- Answers that are the same at each run. Small models on a CPU are not deterministic; tests check the
  shape of an answer, not its text.

## Decisions

The worked example is a test that needs embeddings and text:

```mbt
let request = @ollama.OllamaRequest()
  .with_models([@ollama.OllamaModel("all-minilm"), @ollama.OllamaModel("smollm2:135m")])
@ollama_runtime.with_ollama(session, request, ollama => {
  let url = ollama.connection().base_url() // http://localhost:49800
  // POST <url>/api/embed {"model":"all-minilm","input":"hello"}
  ...
})
```

### OLL-1. Readiness: `GET /` answers 200

The server is ready when `GET /` on `11434/tcp` answers 200. The module uses the default startup timeout
of the core.

Alternatives: a listening-port check, as the Java and Go modules use. The port can listen before the
API serves requests, and an HTTP check costs nothing more. Deliberate difference from Java and Go.

### OLL-2. Models: a validated name type, chosen in code

`OllamaModel(name)` checks the name rule of the spec and raises `InvalidModelName(name)`. The rule
accepts registry names (`all-minilm`), tags (`smollm2:135m`) and Hugging Face names
(`hf.co/org/model:Q4_K_M`). `with_model(model)` adds one model and `with_models(models)` adds a list.
Both keep each model once, in the order of its first addition. Two names are the same model when they
are equal after a name without a tag gets `:latest`, so `all-minilm` and `all-minilm:latest` are one
model.

The request holds models, not text, so an invalid name fails where the caller writes it, before any
container starts.

Alternatives: plain text names checked at start. The error then comes from the runtime, after the image
pull, which is later and slower.

### OLL-3. Pull through the API after readiness

After `Container::start` gives a ready container, the runtime sends, for each model in order:

```text
POST /api/pull
{"model":"<name>","stream":false}
```

Status 200 with `{"status":"success"}` is success. Any other answer raises
`PullFailed(model~, status~, message~)`, where `message` is the `error` field of the JSON answer, or the
raw text when the answer is not JSON. Each pull has a timeout, default 10 minutes, that
`with_pull_timeout` changes; when it ends, the runtime raises `PullTimedOut(model~)`. On any error after
the start, the runtime stops the container (`errdefer`) before the error reaches the caller.

`stream: false` gives one answer at the end, so the runtime does not parse a stream of progress lines.
The pull does not run in `after_start`, because the core runs `after_start` before the wait strategy;
the server does not answer then.

Alternatives:

- `ollama pull <model>` with exec, as Java and Go users do. It needs the exec output to find errors and
  gives no structured error. Deliberate difference: Java and Go leave the pull to the user.
- Pull all models in parallel. The server pulls models one after the other anyway, and the order of
  errors becomes random.

### OLL-4. Connection details

`OllamaConnection` has private fields. The smart constructor
`OllamaConnection(host, port, models)` raises `InvalidPort` when `port` is not 1 to 65535, and copies the
models, so a later change to the caller's array does not change the connection. It gives `host()`,
`port()`, `models()` (a read-only view of the `OllamaModel` values, in the order of the request),
`base_url()` (`http://<host>:<port>`, with brackets for an IPv6 host as the other modules do) and
`openai_url()` (`<base URL>/v1`).

The other modules give public connection records with a plain host and port. Ollama follows the
domain-type rules of AGENTS.md instead, because its connection holds an array: a public array field would
let a caller change the connection.

### TEST-1. Acceptance tests and their models

`tests/ollama-acceptance/` names the two test models in one place:

```mbt
let embedding_model : String = "all-minilm"
let chat_model : String = "smollm2:135m"
```

The tests of a package run at the same time, and each pull downloads the model. So one test starts one
container with both models and checks the scenarios Two models, URLs and OpenAI-compatible API on it.
The failure scenarios (Model does not exist, Server exits during start, Image cannot be pulled, Invalid
name, Scope ends with an error) use containers without models, or none.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The image adds about 6 GB to the disk of the CI `docker` job, which already holds the Artifactory images. | Issue #3 tracks the disk space of the job. Task 4.2 checks that the CI job passes; if the disk is full, issue #3 is a prerequisite. |
| The model registry is slow or down, and the start fails. | The pull timeout ends the wait, and `PullFailed` or `PullTimedOut` names the model, so the cause is clear. |
| `all-minilm` without a tag follows `latest`, which the registry can change. | The tests check that embeddings come back, not their values. A caller who needs a fixed model names a tag. |
| Model output is not deterministic. | The tests check the shape of an answer only. |

## Migration Plan

None. A new module; no existing API changes.
