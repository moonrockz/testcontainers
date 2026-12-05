# Spec Delta

## Purpose

Starts an NGINX web server that serves files and configuration from the test, for example to test
an HTTP client against fixed responses, redirects or a reverse proxy configuration.

## ADDED Requirements

### Requirement: NGINX defaults
The NGINX module SHALL start the official `nginx` image with an Alpine tag that the module version pins and that its README names, and SHALL expose `80/tcp`.

#### Scenario: Default page
- **WHEN** a caller starts the default NGINX request
- **THEN** an HTTP GET for `/` gives status 200

### Requirement: NGINX content
WHEN a caller adds files with paths relative to the web root, the NGINX module SHALL copy them under the web root of the image before start. The module SHALL reject an empty path, an absolute path or a path with a `..` segment with a typed error.

#### Scenario: Serve a file
- **WHEN** a caller adds `data/items.json` with the content `[]`
- **THEN** an HTTP GET for `/data/items.json` gives status 200 and the body `[]`

#### Scenario: Path outside the web root
- **WHEN** a caller adds the path `../etc/passwd`
- **THEN** the call fails with a content path error

### Requirement: NGINX configuration
WHEN a caller gives a server configuration, the NGINX module SHALL use it in place of the default server configuration of the image.

#### Scenario: Custom configuration
- **WHEN** the configuration returns status 204 for `/health`
- **THEN** an HTTP GET for `/health` gives status 204

### Requirement: NGINX readiness and base URL
The NGINX module SHALL treat the container as ready when an HTTP request to port 80 gives any response, and SHALL give the base URL `http://<host>:<mapped port>`.

#### Scenario: Base URL
- **WHEN** the mapped port of `80/tcp` is 49400 on a local Unix socket endpoint
- **THEN** the base URL is `http://localhost:49400`
