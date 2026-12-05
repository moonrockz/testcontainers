# moonrockz/testcontainers

[Testcontainers](https://testcontainers.com) for MoonBit: throwaway Docker containers for
integration tests. A test starts a real PostgreSQL, MySQL, Kafka, S3-compatible store, NGINX or
Spark in a container, waits until it is ready, uses it and removes it.

## Status

**Scaffold.** No module has container support yet. The first OpenSpec change,
[`add-core-and-first-modules`](openspec/changes/add-core-and-first-modules/proposal.md), describes the
core and the first six container modules. See [CONTEXT.md](CONTEXT.md) for the terms.

| Module | Path | Gives |
| --- | --- | --- |
| `moonrockz/testcontainers` | [`pkgs/testcontainers`](pkgs/testcontainers/README.mbt.md) | Container requests, wait strategies, the Docker Engine client and cleanup |
| `moonrockz/testcontainers-postgres` | [`pkgs/testcontainers-postgres`](pkgs/testcontainers-postgres/README.mbt.md) | PostgreSQL |
| `moonrockz/testcontainers-mysql` | [`pkgs/testcontainers-mysql`](pkgs/testcontainers-mysql/README.mbt.md) | MySQL |
| `moonrockz/testcontainers-kafka` | [`pkgs/testcontainers-kafka`](pkgs/testcontainers-kafka/README.mbt.md) | Apache Kafka (KRaft) |
| `moonrockz/testcontainers-s3` | [`pkgs/testcontainers-s3`](pkgs/testcontainers-s3/README.mbt.md) | S3-compatible object storage |
| `moonrockz/testcontainers-nginx` | [`pkgs/testcontainers-nginx`](pkgs/testcontainers-nginx/README.mbt.md) | NGINX |
| `moonrockz/testcontainers-spark` | [`pkgs/testcontainers-spark`](pkgs/testcontainers-spark/README.mbt.md) | Apache Spark with Spark Connect |

The pure packages target wasm, wasm-gc, js and native. Starting containers needs the native target
and a Docker Engine.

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
