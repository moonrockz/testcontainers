# moonrockz/testcontainers-tests

Acceptance tests and domain laws for Testcontainers for MoonBit. This module is a workspace member, and it
is never published.

| Folder | What it tests | Needs Docker |
| --- | --- | --- |
| `support` | Helpers for the other test packages | No |
| `reaper-child` | A program that the reaper test starts and kills | No |
| `docker-support` | `with_docker`, which skips a test or fails it when no Docker Engine answers | No |
| `engine-native` | Checks of the engine package with system tools, such as `tar -t` | No |
| `core-laws` | Property laws of the parsers and the HTTP codec | No |
| `core-acceptance` | Scenarios that need no Docker Engine: endpoint discovery (moonspec) and a socket that refuses connections | No |
| `core-docker-acceptance` | The scenarios of the core specs against a real Docker Engine | Yes |
| `<module>-acceptance` | The scenarios of each container module against a real Docker Engine | Yes |

A package that needs Docker has the line `// Needs a Docker Engine` in its `moon.pkg`. `mise run test`
skips these packages, and `mise run test:docker` runs only them, on the native target.

When no Docker Engine answers, a Docker test prints `skipped: Docker is not available` and returns. When
`TESTCONTAINERS_REQUIRE_DOCKER` is `true`, as in CI, it fails instead.
