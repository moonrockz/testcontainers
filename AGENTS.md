# Agent instructions

This is a MoonBit monorepo that brings [Testcontainers](https://testcontainers.com) to MoonBit:
throwaway Docker containers for integration tests. Read README.md for the actual implementation
status. Do not claim that scaffold packages implement their documented contracts. See
[CONTEXT.md](CONTEXT.md) for the terms.

## Toolchain and checks

- mise pins every tool in `.config/mise/config.toml`. Run `mise trust` and `mise install` once.
- Keep the MoonBit version and all platform URLs in sync, together with `tools/moonbit-core-pin.json`
  and the `hustcer/setup-moonbit` versions in `.github/workflows/`.
- `moon.work` lists all members. Libraries go under `pkgs/`. Acceptance and law suites go under `tests/`.
  Add every module to `moon.work`.
- Run `mise run format` before you commit MoonBit code.
- `mise run lint`, `mise run validate` and `mise run test` must pass before a push.
- `mise run check` adds all-target builds. Run `mise run test:scripts` after a change to a task script.
- Install the lefthook hooks with `mise run hooks:install`.
- Use Conventional Commits in plain English, with no AI attribution and no `Co-Authored-By` lines.
- Put runnable doc examples in `mbt check` fences in `README.mbt.md` files.

## Task scripts

Write task and automation scripts in MoonBit, as standalone `.mbtx` scripts, not as bash or PowerShell.
One script then works on every platform, and it uses the toolchain that mise already installs.

- Put the script in `scripts/` and run it with `moonx scripts/<name>.mbtx`. Declare its mise task in
  `.config/mise/config.toml`: `run = "moonx scripts/<name>.mbtx"`.
- Pin the version of each import, for example `"moonbitlang/async@0.22.11/process"`. Use
  `moonbitlang/async` for processes, files and stdio, and `moonbitlang/core/env` for arguments,
  environment variables and exit codes.
- `@env.args()[0]` is the script binary. Task arguments start at index 1 (`mise run task -- arg`).
- Put the `import { ... }` block in frontmatter, between two `----` lines at the start of the file, and
  put the doc comment after it.
- Exit with 1 for a failure and 2 for a usage error.

## Development style

- Prioritize functional programming. Use a functional core for domain rules and transformations,
  with an imperative shell for I/O. Pass dependencies and inputs explicitly; return values and
  decisions from the core for the shell to act on.
- Container requests, wait strategy descriptions, Engine API messages and connection details are
  pure values. Only the runtime packages talk to Docker, open sockets, read the environment or read
  the clock.
- Use MoonBit's custom constructor functions for APIs we own: `fn Foo::Foo(...) -> Foo`, or
  `fn Fallible::Fallible(...) -> Fallible raise MyErrorType` for fallible construction. Prefer these
  over `::new`.
- Protect immutability through the whole value graph. Do not expose mutable maps, arrays or other
  aliases that let callers invalidate a domain value.
- Use algebraic data types. Represent alternatives with enums and related data with structs. Make
  invalid states unrepresentable and handle alternatives with exhaustive pattern matching.
- Use typestate when operations depend on lifecycle state, for example a request that is not started
  and a container that is running. Give states distinct types, so the compiler enforces operation order.
- Local mutation inside an implementation is allowed for performance. Do not let a mutable alias escape.

## Domain types

Do not use primitive obsession. Parse, do not validate. Make invalid states unrepresentable. These
rules come before convenience, and the `code-reviewer` agents check them first.

- When a value has rules, make a type for it. Do not use a raw `String`, `Int`, `Array` or `Map` for
  it. Examples: image references, ports, protocols, container identifiers, label keys, environment
  variable names, durations, database names and user names.
- Give each type a smart constructor, for example
  `fn ImageReference::ImageReference(text : String) -> ImageReference raise ImageReferenceError`.
  Keep the fields private, so the constructor is the only way to make a value.
- Parse one time, at the boundary where the raw value enters. After the parse, pass the type.
- Use an enum for a fixed set of cases, not a string or an integer code.
- A parse failure is a typed `suberror` that names the input and the rule it breaks.
- Test each rule of a smart constructor with values on each side of the limit.
- Free text that has no rules, such as a log line or a message, can stay a `String`.

## Testing style

- Keep focused unit tests beside the package. Pure packages test on wasm, wasm-gc, js and native.
- Write acceptance tests with `moonrockz/moonspec`, using Gherkin features and step definitions under
  `tests/<area>-acceptance/`. Exercise public APIs and keep scenario state local to each World.
- Exception: moonspec steps are synchronous, and a scenario that starts containers needs async calls.
  Write each such scenario as an `async test` named after the spec scenario, in a package marked
  `// Needs a Docker Engine`, and keep its state local to the test. Use moonspec for the scenarios that
  need no Docker Engine. The design of `add-core-and-first-modules` records this decision.
- Use `moonrockz/expect` for assertions. Group independent assertions with `expect_all`.
- Establish laws with property-based tests under `tests/<area>-laws/`, with explicit seeds, case counts
  and size limits.
- Tests that start real containers need Docker. They run on native only, and they say so in their
  `moon.pkg`. When Docker is not available, they report a skip and do not pass silently.

## Review guidelines

Review each change against this file. The full checklist is the skill
`.agents/skills/code-review/SKILL.md`. It is the one source for every agent tool: the
`code-reviewer` agents in `.claude/agents/`, `.cursor/agents/`, `.codex/agents/` and
`.github/agents/` only point to it. Change the checklist only in the skill.

## Requirements and design (OpenSpec)

`openspec/` holds the committed requirements (`openspec/specs/`) and change proposals
(`openspec/changes/`). mise pins the OpenSpec CLI. `openspec/config.yaml` gives the project context
and the rules for each artifact.

- The schema is `mission-control`, in `openspec/schemas/mission-control/`. It comes from
  [moonrockz/mission-control](https://github.com/moonrockz/mission-control). It is a spec-driven
  workflow with a Markdown `design.md`. When you take a newer copy, copy the files from
  mission-control and run `mise run openspec:validate`.
- Start a change with the `openspec-propose` skill, then use `openspec-apply-change` and
  `openspec-archive-change`. The other skills are `openspec-explore`, `openspec-update-change` and
  `openspec-sync-specs`. Invoke skills with `$` in Codex and `/` in Claude, Copilot, Cursor and Grok.
- `mise run openspec:setup` checks the schema and regenerates the core agent skills with isolated
  global preferences. Do not edit the generated skill files.
- Run `mise run openspec:validate` before you push a change to `openspec/`. `mise run validate`
  includes it.
- Write each requirement sentence in EARS form, such as `WHEN <trigger>, the <system> SHALL <response>`.
- A plan for an OpenSpec change is scratch work in `.dev/`. The requirements and `tasks.md` of the
  change win when they and the plan disagree, and `tasks.md` is the record of progress.

## Working documents

`.dev/` is a gitignored area for AI-assisted work: specs, plans, brainstorming notes, scratch scripts
and their output. Never stage it. Do not put working plans under `docs/`.

## Product layout

- `pkgs/testcontainers` (`moonrockz/testcontainers`) is the core: container requests, wait
  strategies, the Docker Engine client, the resource reaper and the running container.
- `pkgs/testcontainers-postgres`, `-mysql`, `-kafka`, `-s3`, `-nginx`, `-spark`, `-artifactory`,
  `-openartifact` and `-ollama` are the container modules. Each one imports the core (and
  `-artifactory` and `-openartifact` also import `-postgres`).

## Releases

- The root `moon.mod` is the version source. `validate:versions` checks all members and version functions.
- `0.0.0` is an unpublished scaffold. Do not publish it.
- Read `.claude/skills/release-manager/SKILL.md` for release and troubleshooting instructions.
- `mise run release:prepare -- X.Y.Z` requires clean main and creates a local release branch. It runs
  the shared version setter and prepends a git-cliff changelog section.
- `scripts/publish.mbtx` publishes the public modules in dependency order. Keep its module list in
  sync with `moon.work`, `public_modules` in `scripts/release.mbtx` and the README.
- Rerun failed jobs on transient failures. Never replace tags or published versions.

## Tracking

Use Beads for all work. Database `testcontainers` syncs only with
`git+https://github.com/moonrockz/testcontainers.git`.

- Fresh clone: `bd bootstrap`. With no remote data: `bd init -p testcontainers`.
- `bd prime` prints the workflow; `bd ready` lists unblocked work.
- Claim before you start with `bd update <id> --claim`; close when complete; sync at session end.
- Each OpenSpec change has an owning epic. Each numbered task group has a child task.
- Sync Beads data with `bd dolt pull` and `bd dolt push`; the data lives in this repository under
  `refs/dolt/data`.
