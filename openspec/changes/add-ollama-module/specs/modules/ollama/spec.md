# Spec Delta

## Purpose

Starts an Ollama server for a test, pulls the models that the test chooses before the test gets the
server, and gives the URLs of the native Ollama API and the OpenAI-compatible API. Models run on the CPU.

```text
test --with_model("all-minilm")--> module --start--> ollama :11434
                                   module --POST /api/pull {"model":"all-minilm"}--> ollama
test <--base URL, /v1 URL, models-- module
```

## ADDED Requirements

### Requirement: Ollama defaults
The Ollama module SHALL start the `ollama/ollama` image with a tag that the module version pins and that its README names, SHALL expose `11434/tcp`, and SHALL pull no model when the request names none.

#### Scenario: Default request
- **WHEN** a caller starts the default request
- **THEN** `GET /api/version` answers with status 200 and the version of the pinned tag, and `GET /api/tags` lists no model

### Requirement: Ollama readiness
The Ollama module SHALL treat the server as ready when `GET /` answers with status 200, and SHALL raise a not-ready error that holds the last log lines WHEN the server is not ready before the startup timeout.

#### Scenario: Server exits during start
- **WHEN** the container of the request exits before `GET /` answers with status 200
- **THEN** the start fails with a not-ready error that holds the exit code, and no container of the request remains

### Requirement: Ollama model names
The Ollama module SHALL accept a model name of 1 to 200 characters that starts with a letter or a digit and has only letters, digits, `.`, `_`, `-`, `:` and `/`, and SHALL refuse any other name before it starts a container. A name without a tag SHALL mean the tag `latest`, as the Ollama server does.

#### Scenario: Valid names
- **WHEN** a caller names the models `all-minilm`, `smollm2:135m` and `hf.co/org/model:Q4_K_M`
- **THEN** the module accepts each name

#### Scenario: Invalid name
- **WHEN** a caller names the model `bad name`
- **THEN** the call fails with an error that names `bad name`, and no container starts

### Requirement: Ollama model choice
The Ollama module SHALL let the caller choose the models of a request in code, one at a time or as a list, and SHALL keep each name once, in the order of its first addition.

#### Scenario: Same model twice
- **WHEN** a caller adds the model `all-minilm` two times
- **THEN** the request holds `all-minilm` once

### Requirement: Ollama model pull
WHEN the server is ready, the Ollama module SHALL pull each model of the request, in order, and SHALL give the container only after all pulls succeed. WHEN a pull fails or does not finish before the pull timeout, the module SHALL fail the start with an error that names the model and holds the message of the server, and SHALL remove the container.

#### Scenario: Two models
- **WHEN** a caller starts a request with the models `all-minilm` and `smollm2:135m`
- **THEN** `GET /api/tags` lists `all-minilm:latest` and `smollm2:135m` when the container is given, `POST /api/embed` with `all-minilm` answers with embeddings, and `POST /api/generate` with `smollm2:135m` answers with text

#### Scenario: Model does not exist
- **WHEN** a caller starts a request with a model name that the registry does not have
- **THEN** the start fails with a pull error that names the model and holds the message of the server, and no container of the request remains

### Requirement: Ollama connection details
WHEN an Ollama container runs, the module SHALL give the base URL `http://<host>:<mapped port>`, the OpenAI-compatible URL `<base URL>/v1` and the names of the pulled models in the order of the request.

#### Scenario: URLs
- **WHEN** the mapped port of `11434/tcp` is 49800 on a local Unix socket endpoint
- **THEN** the base URL is `http://localhost:49800` and the OpenAI-compatible URL is `http://localhost:49800/v1`

#### Scenario: OpenAI-compatible API
- **WHEN** a client sends `POST /v1/embeddings` with the model `all-minilm` to a container that pulled it
- **THEN** the answer has status 200

### Requirement: Ollama start failures
WHEN no Docker Engine answers or the image cannot be pulled, the Ollama module SHALL fail the start with the error of the core and SHALL leave no container.

#### Scenario: Image cannot be pulled
- **WHEN** a caller starts a request with an image tag that the registry does not have
- **THEN** the start fails with a start error at the image pull step that names the image, and no container of the request remains

### Requirement: Ollama cleanup
The Ollama module SHALL remove the container when the caller stops it or the scope of the container ends, also when the scope ends with an error.

#### Scenario: Scope ends with an error
- **WHEN** the body of the scope raises an error
- **THEN** the container of the request does not remain, and the error reaches the caller
