# Tasks

## 1. Workspace

Beads: `testcontainers-lhs.1`

- [x] 1.1 Scaffold `pkgs/testcontainers-ollama` like the other modules (moon.mod, LICENSE, `src/lib.mbt` with the version and its test, both READMEs), and add it to `moon.work`, `tests/moon.mod`, `scripts/versions.mbtx`, `scripts/publish.mbtx` and `scripts/release.mbtx`; verify `mise run validate` and `mise run test:scripts` pass.

## 2. Pure package

Beads: `testcontainers-lhs.2`

- [x] 2.1 Add `OllamaModel` with the name rule and the `latest` tag rule (OLL-2), and `OllamaRequest` with `with_image`, `with_model`, `with_models` and `with_pull_timeout`; pin `ollama/ollama:0.40.21`; verify unit tests on four targets for the scenarios Valid names, Invalid name and Same model twice.
- [x] 2.2 Add the container request (`11434/tcp`, readiness `GET /`, OLL-1), the pull request body, the pull answer check with `PullFailed` (OLL-3), and `OllamaConnection` with `base_url()` and `openai_url()` (OLL-4); verify unit tests on four targets for the scenario URLs, a 200 pull answer, and a 500 answer with an `error` field.
- [x] 2.3 Document the module, the pinned image and its size, the models chosen in code, the pull timeout, CPU-only use and the URLs in both READMEs, and add the module to the root README table and `tests/README.md`; verify the README examples compile and `mise run lint` passes.

## 3. Runtime

Beads: `testcontainers-lhs.3`

- [x] 3.1 Add `run`, `with_ollama`, `OllamaContainer` and the pull steps after readiness, with the pull timeout and `PullTimedOut`, and the stop of the container on any error after the start (OLL-3); verify `moon check --deny-warn --target native` passes.
- [x] 3.2 Add `tests/ollama-acceptance/` with the two test models named in one place (TEST-1), and verify the scenarios Default request, Two models, URLs, OpenAI-compatible API, Model does not exist, Server exits during start, Image cannot be pulled, Invalid name and Scope ends with an error, plus a README test that checks the pinned tag and that both READMEs are the same.

## 4. Integration check

Beads: `testcontainers-lhs.4`

- [ ] 4.1 Run `mise run format`, `mise run lint`, `mise run validate`, `mise run test` and `mise run test:docker`, and verify that `docker ps -a --filter label=org.testcontainers` lists nothing after the runs.
- [ ] 4.2 Push the branch, open a pull request stacked on pull request #2, run the CI workflow on the branch (CI runs on pull requests to `main` only), and verify that every job passes, `Test with Docker` and the leftover check included.

## Workflow follow-up

- Follow AGENTS.md for review, archive, Beads closure and release approval.
- Land after `add-artifact-repository-modules`; retarget the pull request when that change merges.
