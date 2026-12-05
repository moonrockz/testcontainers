# Spec Delta

## Purpose

Starts Apache Spark with a Spark Connect server for a test. A Spark Connect client connects to the
`sc://` URL and runs DataFrame and SQL work in the container, in local mode.

## ADDED Requirements

### Requirement: Spark defaults
The Spark module SHALL start the official `apache/spark` image with a tag that the module version pins and that its README names, SHALL run the Spark Connect server in the foreground in local mode, and SHALL expose `15002/tcp` for Spark Connect and `4040/tcp` for the Spark UI.

#### Scenario: Default request
- **WHEN** a caller starts the default Spark request
- **THEN** the Spark UI REST endpoint `/api/v1/applications` lists one running application

### Requirement: Spark settings
The Spark module SHALL let a caller set the image and add Spark configuration entries, and SHALL give each entry to the Spark Connect server as `--conf <key>=<value>`. The module SHALL reject a configuration key that is empty or does not start with `spark.`.

#### Scenario: Configuration entry
- **WHEN** a caller adds `spark.sql.shuffle.partitions=4`
- **THEN** the Spark UI REST endpoint reports `spark.sql.shuffle.partitions` with the value `4`

#### Scenario: Invalid key
- **WHEN** a caller adds the key `sql.shuffle.partitions`
- **THEN** the call fails with a configuration key error

### Requirement: Spark readiness
The Spark module SHALL treat the container as ready when the server logs that the Spark Connect server started and `15002/tcp` listens.

#### Scenario: Ready
- **WHEN** the server logs that the Spark Connect server started
- **THEN** the module gives the container after the port listens

### Requirement: Spark connection details
WHEN a Spark container runs, the module SHALL give the Spark Connect URL `sc://<host>:<mapped port of 15002>` and the Spark UI URL `http://<host>:<mapped port of 4040>`.

#### Scenario: Connect URL
- **WHEN** the mapped port of `15002/tcp` is 49500 on a local Unix socket endpoint
- **THEN** the Spark Connect URL is `sc://localhost:49500`
