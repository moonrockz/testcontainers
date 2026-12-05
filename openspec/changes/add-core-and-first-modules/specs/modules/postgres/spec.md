# Spec Delta

## Purpose

Starts a PostgreSQL server for a test and gives its connection details. A test changes only what
it needs: the defaults give a database `test` with the user `test` and the password `test`.

## ADDED Requirements

### Requirement: PostgreSQL defaults
The PostgreSQL module SHALL start the official `postgres` image with a tag that the module version pins and that its README names, with the database `test`, the user `test` and the password `test`, and SHALL expose `5432/tcp`.

#### Scenario: Default request
- **WHEN** a caller starts the default PostgreSQL request
- **THEN** `psql -U test -d test -c "SELECT 1"` in the container succeeds

### Requirement: PostgreSQL settings
The PostgreSQL module SHALL let a caller set the image, the database name, the user and the password, and SHALL reject an empty database name, an empty user or an empty password with a typed error.

#### Scenario: Empty password
- **WHEN** a caller sets the password to an empty text
- **THEN** the call fails with a password error

### Requirement: PostgreSQL init scripts
WHEN a caller adds init scripts, the PostgreSQL module SHALL copy them, in the order given, into the init folder of the image before start, so that the server runs them before the container is ready.

#### Scenario: Init script runs
- **WHEN** a caller adds `CREATE TABLE items (id int);` as an init script
- **THEN** the table `items` exists when the container is ready

### Requirement: PostgreSQL readiness
The PostgreSQL module SHALL treat the container as ready only when the server accepts TCP connections inside the container after the init scripts are complete.

#### Scenario: Ready after init
- **WHEN** an init script takes 5 seconds
- **THEN** the module gives the container only after the script is complete

### Requirement: PostgreSQL connection details
WHEN a PostgreSQL container runs, the module SHALL give the host, the mapped port, the database, the user, the password and the connection URL `postgres://<user>:<password>@<host>:<port>/<database>`, with each part percent-encoded.

#### Scenario: Password with special characters
- **WHEN** the password is `p@ss/word`
- **THEN** the connection URL contains `p%40ss%2Fword`
