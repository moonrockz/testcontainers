# Spec Delta

## Purpose

Starts a single-node Apache Kafka broker in KRaft mode, without ZooKeeper, for a test. Kafka
clients connect to the address that the broker advertises, so the broker must advertise the mapped
port, which is known only after the container starts. The module gives one address for clients on
the test host and one for containers on the same network.

## ADDED Requirements

### Requirement: Kafka defaults
The Kafka module SHALL start the official `apache/kafka` image with a tag that the module version pins and that its README names, as one combined broker and controller node in KRaft mode, and SHALL expose the host listener port `9092/tcp`.

#### Scenario: Default request
- **WHEN** a caller starts the default Kafka request
- **THEN** `kafka-topics.sh --create --topic t1` against the network listener in the container succeeds

### Requirement: Kafka host listener
WHEN a Kafka container runs, the Kafka module SHALL make the broker advertise `<container host>:<mapped port of 9092/tcp>` on its host listener, and SHALL give this value as the bootstrap servers for the test host.

#### Scenario: Advertised address
- **WHEN** the mapped port of `9092/tcp` is 49200 on a local Unix socket endpoint
- **THEN** the bootstrap servers are `localhost:49200` and the broker metadata advertises `localhost:49200` on the host listener

### Requirement: Kafka network listener
WHEN a request attaches the Kafka container to a network with an alias, the Kafka module SHALL make the broker advertise `<alias>:9093` on a second listener, and SHALL give this value as the bootstrap servers for that network.

#### Scenario: Other container
- **WHEN** the alias is `kafka` on network N
- **THEN** the network bootstrap servers are `kafka:9093`

### Requirement: Kafka settings
The Kafka module SHALL let a caller set the image and add broker settings as environment variables whose names start with `KAFKA_`, and SHALL reject a setting that changes the listeners, the advertised listeners or the node role, because the module owns them.

#### Scenario: Owned setting
- **WHEN** a caller sets `KAFKA_ADVERTISED_LISTENERS`
- **THEN** the call fails with a reserved setting error

### Requirement: Kafka readiness
The Kafka module SHALL treat the container as ready when the broker logs that the server started with the advertised listeners in place.

#### Scenario: Ready
- **WHEN** the broker logs that the Kafka server started
- **THEN** the module gives the container
