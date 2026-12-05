# Proposal

## Why

Code that calls a large language model is hard to test. A test that calls a hosted model needs an API
key, costs money, and gives a different answer at each run. A mock of the model API does not find
errors in the requests. [Ollama](https://ollama.com) runs small open models on a CPU and serves them
through an HTTP API and an OpenAI-compatible API, so a test can use a real model in a throwaway
container.

Example: a test starts `OllamaRequest().with_model(OllamaModel("all-minilm"))`, gets the base URL, sends
`POST /api/embed` with the model `all-minilm`, and gets embeddings. The module pulled the model before
it gave the container to the test, and it removes the container when the test scope ends.

## What Changes

- Add the module `moonrockz/testcontainers-ollama`:
  - The pure package `moonrockz/testcontainers-ollama` gives `OllamaRequest`, `OllamaModel` and
    `OllamaConnection`, on wasm, wasm-gc, js and native.
  - The native package `moonrockz/testcontainers-ollama/runtime` gives `run`, `with_ollama` and
    `OllamaContainer`.
  - The module starts `ollama/ollama` with a pinned tag and exposes `11434/tcp`.
  - The caller chooses the models in code: `with_model` adds one model and `with_models` adds a list.
    When the server is ready, the module pulls each model of the request, in order, before it gives
    the container. A model that the server cannot pull fails the start, and the module removes the
    container.
  - The module gives the base URL, the OpenAI-compatible URL (`<base URL>/v1`) and the pulled models.
- Add acceptance tests in `tests/ollama-acceptance/`. They pull two small models: `all-minilm`
  (embeddings, about 46 MB) and `smollm2:135m` (text generation, about 271 MB). The tests name the two
  models in one place, so that a later change can choose other models.
- Register the module in the workspace, the version check, the release scripts and the root README.

Out of scope:

- GPU access. The core cannot request devices yet, so the server runs models on the CPU.
- A model cache between test runs, and a commit of the container with its models to an image (as the
  Java module `commitToImage` does). The core has no volumes and no commit yet.
- Model creation from a Modelfile, model removal and other model management.
- A client for the Ollama API. The module gives URLs and model names; a test brings its own client or
  uses `@runtime.http_request`.

## Capabilities

### New Capabilities

- `modules/ollama`: The Ollama server container, the models that it pulls at start, and its connection
  details.

### Modified Capabilities

None. The module uses the core capabilities of `add-core-and-first-modules` as they are.

## Tracking

Beads epic `testcontainers-lhs`, with one child task per task group.

## Impact

- New published module: `moonrockz/testcontainers-ollama`, with the packages
  `moonrockz/testcontainers-ollama` and `moonrockz/testcontainers-ollama/runtime`.
- Workspace files: `moon.work`, `tests/moon.mod`, `scripts/versions.mbtx`, `scripts/publish.mbtx`,
  `scripts/release.mbtx`, `README.md` and `tests/README.md`.
- CI: the `docker` job pulls `ollama/ollama` (3.47 GB compressed, about 6 GB on disk) and the two test
  models (about 317 MB) at each run. Issue #3 tracks the disk space of that job; this image makes its
  margin smaller.
- The change is stacked on `add-artifact-repository-modules` (pull request #2). It lands after that
  change.
