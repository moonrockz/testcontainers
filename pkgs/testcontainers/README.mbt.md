# moonrockz/testcontainers

Testcontainers for MoonBit: throwaway Docker containers for integration tests, with wait strategies and
automatic cleanup. This module gives the core library.

**Status: pre-release (0.0.0, not published).** Do not depend on it before the first release, 0.1.0.

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers` | Container requests, wait strategies, Docker endpoint discovery, session labels and reaper settings | all four |
| `moonrockz/testcontainers/engine` | The Docker Engine API requests and answers, HTTP/1.1, stream frames and tar archives | all four |
| `moonrockz/testcontainers/runtime` | Sessions, the container lifecycle, wait checks, the Ryuk resource reaper and networks | native |

The package READMEs in `src/` and `src/runtime/` give the details and examples. The modules
`testcontainers-postgres`, `-mysql`, `-kafka`, `-s3`, `-nginx` and `-spark` build on this module.
