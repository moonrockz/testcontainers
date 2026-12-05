# Spec Delta

## Purpose

Lets containers of one test reach each other by name, for example a Spark container that reads from
an S3 container at `http://s3:9090`. A network belongs to a session and is removed with it.

## ADDED Requirements

### Requirement: Create a network
WHEN a caller creates a network in a session, the library SHALL create a Docker bridge network with a unique name and the session labels, and SHALL remove it when its scope or its session ends.

#### Scenario: Network removed
- **WHEN** a network scope ends
- **THEN** the Docker Engine no longer has the network

### Requirement: Network aliases
WHEN a request attaches a container to a network with aliases, the library SHALL connect the container to that network before start, so that other containers on the network reach it by each alias.

#### Scenario: Reach by alias
- **WHEN** container A has the alias `db` on network N and container B is on network N
- **THEN** `getent hosts db` in container B gives the address of container A

### Requirement: Network aliases are valid host names
The library SHALL accept a network alias only when it is a valid DNS label of 1 to 63 characters of letters, digits and hyphens that does not start or end with a hyphen, and SHALL reject other values with a typed error.

#### Scenario: Limits
- **WHEN** the aliases are `a`, a 63-character label, a 64-character label and `-db`
- **THEN** the first two are accepted and the last two fail with an alias error
