# moonrockz/testcontainers

[Testcontainers](https://testcontainers.com) for MoonBit: throwaway Docker containers for
integration tests. A test starts a real PostgreSQL, MySQL, Kafka, S3-compatible store, NGINX or
Spark in a container, waits until it is ready, uses it and removes it.

## Status

**Pre-release (0.0.0, not published).** The core and the six container modules implement the OpenSpec
change [`add-core-and-first-modules`](openspec/changes/add-core-and-first-modules/proposal.md). The
change waits for review and a Linux CI run with Docker. The first release is 0.1.0. See
[CONTEXT.md](CONTEXT.md) for the terms.

| Module | Path | Gives |
| --- | --- | --- |
| `moonrockz/testcontainers` | [`pkgs/testcontainers`](pkgs/testcontainers/README.mbt.md) | Container requests, wait strategies, the Docker Engine client, networks and cleanup with Ryuk (`testcontainers/ryuk:0.14.0`) |
| `moonrockz/testcontainers-postgres` | [`pkgs/testcontainers-postgres`](pkgs/testcontainers-postgres/README.mbt.md) | PostgreSQL (`postgres:18.7-alpine`) |
| `moonrockz/testcontainers-mysql` | [`pkgs/testcontainers-mysql`](pkgs/testcontainers-mysql/README.mbt.md) | MySQL (`mysql:8.4.13`) |
| `moonrockz/testcontainers-kafka` | [`pkgs/testcontainers-kafka`](pkgs/testcontainers-kafka/README.mbt.md) | Apache Kafka in KRaft mode (`apache/kafka:4.4.0`) |
| `moonrockz/testcontainers-s3` | [`pkgs/testcontainers-s3`](pkgs/testcontainers-s3/README.mbt.md) | S3-compatible object storage (`adobe/s3mock:4.12.4`, `rustfs/rustfs:1.0.7`) |
| `moonrockz/testcontainers-nginx` | [`pkgs/testcontainers-nginx`](pkgs/testcontainers-nginx/README.mbt.md) | NGINX (`nginx:1.29.8-alpine`) |
| `moonrockz/testcontainers-spark` | [`pkgs/testcontainers-spark`](pkgs/testcontainers-spark/README.mbt.md) | Apache Spark with Spark Connect (`apache/spark:4.3.0`) |
| `moonrockz/testcontainers-artifactory` | [`pkgs/testcontainers-artifactory`](pkgs/testcontainers-artifactory/README.mbt.md) | JFrog Artifactory OSS and JFrog Container Registry, with PostgreSQL (`releases-docker.jfrog.io/jfrog/artifactory-oss:7.161.26`, `releases-docker.jfrog.io/jfrog/artifactory-jcr:7.161.26`) |
| `moonrockz/testcontainers-openartifact` | [`pkgs/testcontainers-openartifact`](pkgs/testcontainers-openartifact/README.mbt.md) | OpenArtifact with PostgreSQL (`ghcr.io/openartifact/openartifact:0.26.0`) |
| `moonrockz/testcontainers-ollama` | [`pkgs/testcontainers-ollama`](pkgs/testcontainers-ollama/README.mbt.md) | Ollama, with models pulled at start (`ollama/ollama:0.40.21`) |

Each module has a pure package for wasm, wasm-gc, js and native, and a `runtime` package that starts
containers. The `runtime` packages need the native target and a Docker Engine.

```moonbit nocheck
///|
async test "orders are saved" {
  @runtime.with_session(session => {
    @postgres_runtime.with_postgres(session, @postgres.PostgresRequest(), pg => {
      let url = pg.connection_url() // postgres://test:test@localhost:55021/test
      ...
    })
  })
}
```

## Development

[mise](https://mise.jdx.dev) pins every tool, including the MoonBit toolchain and OpenSpec.

```sh
mise trust
mise install
mise run hooks:install
```

| Task | What it does |
| --- | --- |
| `mise run format` | Format MoonBit code |
| `mise run lint` | Check YAML, MoonBit formatting and `moon check` |
| `mise run validate` | Check the workspace structure, versions and OpenSpec specs and changes |
| `mise run test` | Run the tests on wasm, wasm-gc, js and native (args: targets) |
| `mise run test:docker` | Run the tests that start real containers, on native (needs a Docker Engine) |
| `mise run build` | Build all targets (args: targets, `--release`) |
| `mise run check` | Run lint, validate, test and build, as CI does |
| `mise run test:scripts` | Test the task scripts in `scripts/` |
| `mise run openspec:validate` | Validate the schema and the OpenSpec specs and changes in strict mode |
| `mise run openspec:setup` | Check the schema and regenerate the OpenSpec agent skills |

Requirements and designs are in [`openspec/`](openspec/). They use the `mission-control` schema from
[moonrockz/mission-control](https://github.com/moonrockz/mission-control). Work is tracked with
[Beads](https://github.com/steveyegge/beads). See [AGENTS.md](AGENTS.md) for the repository
conventions and the release process.

## License

[Apache-2.0](LICENSE)
