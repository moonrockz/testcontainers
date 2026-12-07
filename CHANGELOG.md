# Changelog

All notable changes to Testcontainers for MoonBit are listed here, newest first.
Versions follow [Semantic Versioning](https://semver.org); while the version
is 0.x, a minor release can contain breaking changes.

<!-- git-cliff: end of header -->


## [0.1.0] - 2026-12-07

Initial release of Testcontainers for MoonBit: the core library (`moonrockz/testcontainers`) and nine container modules (`-postgres`, `-mysql`, `-kafka`, `-s3`, `-nginx`, `-spark`, `-artifactory`, `-openartifact`, and `-ollama`). Each module splits its pure request and connection types (supporting `wasm`, `wasm-gc`, `js`, and `native`) from its native `runtime` package backed by Docker Engine and automatic Ryuk cleanup.

### 🚀 Features

- Add the core and the first six container modules ([#1](https://github.com/moonrockz/testcontainers/pull/1)) by @DamianReeves
- Add the Artifactory, OpenArtifact and Ollama modules ([#2](https://github.com/moonrockz/testcontainers/pull/2)) by @DamianReeves

### 📚 Documentation

- *(openspec)* Propose the core and the first six container modules by @DamianReeves

### 🏗️ Build and CI

- Scaffold the Testcontainers for MoonBit workspace by @DamianReeves
- Log the disk space of the docker job ([#4](https://github.com/moonrockz/testcontainers/pull/4)) by @DamianReeves

### ⚙️ Maintenance

- Initialize Beads issue tracking by @DamianReeves


