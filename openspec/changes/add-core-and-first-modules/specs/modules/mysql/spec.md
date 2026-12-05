# Spec Delta

## Purpose

Starts a MySQL server for a test and gives its connection details. The defaults give a database
`test` with the user `test` and the password `test`.

## ADDED Requirements

### Requirement: MySQL defaults
The MySQL module SHALL start the official `mysql` image with a tag that the module version pins and that its README names, with the database `test`, the user `test`, the password `test` and a root password, and SHALL expose `3306/tcp`.

#### Scenario: Default request
- **WHEN** a caller starts the default MySQL request
- **THEN** `mysql -h 127.0.0.1 -u test -ptest test -e "SELECT 1"` in the container succeeds

### Requirement: MySQL settings
The MySQL module SHALL let a caller set the image, the database name, the user and the password, and SHALL reject an empty database name, an empty user or an empty password with a typed error. WHEN the user is `root`, the module SHALL set only the root password to the given password.

#### Scenario: Root user
- **WHEN** a caller sets the user to `root` and the password to `secret`
- **THEN** `mysql -h 127.0.0.1 -u root -psecret -e "SELECT 1"` in the container succeeds

### Requirement: MySQL init scripts
WHEN a caller adds init scripts, the MySQL module SHALL copy them, in the order given, into the init folder of the image before start.

#### Scenario: Init script runs
- **WHEN** a caller adds `CREATE TABLE items (id int);` as an init script
- **THEN** the table `items` exists in the database when the container is ready

### Requirement: MySQL readiness
The MySQL module SHALL treat the container as ready only when the server accepts TCP connections for the configured user inside the container after the init scripts are complete.

#### Scenario: Temporary server
- **WHEN** the image runs its temporary init server
- **THEN** the module does not treat the container as ready until the final server accepts TCP connections

### Requirement: MySQL connection details
WHEN a MySQL container runs, the module SHALL give the host, the mapped port, the database, the user, the password and the connection URL `mysql://<user>:<password>@<host>:<port>/<database>`, with each part percent-encoded.

#### Scenario: Connection URL
- **WHEN** the defaults are used and the mapped port is 49153
- **THEN** the connection URL is `mysql://test:test@localhost:49153/test` on a local Unix socket endpoint
