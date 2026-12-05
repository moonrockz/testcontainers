# Spec Delta

## Purpose

Starts S3-compatible object storage for a test and gives the endpoint, region and credentials that
an S3 client needs. The module has more than one backend, because no single free image gives both
full S3 behavior and buckets that exist at start.

| Backend | Use it for |
| --- | --- |
| `s3mock` (default) | Fast tests that need buckets at start; any credentials are accepted |
| `rustfs` | Tests that need S3 authentication behavior |

## ADDED Requirements

### Requirement: S3 backends
The S3 module SHALL support the backends `s3mock` (the `adobe/s3mock` image) and `rustfs` (the `rustfs/rustfs` image), each with a tag that the module version pins and that its README names. The default backend SHALL be `s3mock`.

#### Scenario: Default backend
- **WHEN** a caller starts the default S3 request
- **THEN** an S3 `ListBuckets` request to the endpoint succeeds

### Requirement: S3 initial buckets
WHEN a caller gives initial bucket names for the `s3mock` backend, the S3 module SHALL make the container create those buckets before it is ready. The module SHALL accept a bucket name only when it follows the S3 bucket naming rules, and SHALL reject others with a typed error.

#### Scenario: Buckets exist
- **WHEN** a caller gives the buckets `uploads` and `reports`
- **THEN** an S3 `HeadBucket` request for each bucket succeeds when the container is ready

#### Scenario: Invalid bucket name
- **WHEN** a caller gives the bucket name `Uploads_1`
- **THEN** the call fails with a bucket name error that names `Uploads_1`

### Requirement: S3 initial buckets need s3mock
The S3 module SHALL offer initial buckets only for the `s3mock` backend, so that a request for initial buckets on another backend cannot be made.

#### Scenario: RustFS request
- **WHEN** a caller makes a `rustfs` request
- **THEN** the request has no operation to add initial buckets

### Requirement: S3 credentials
The S3 module SHALL give an access key and a secret key for each backend. For `rustfs`, the module SHALL configure the server with them, and SHALL let a caller set them. The secret key SHALL have at least 8 characters.

#### Scenario: Short secret key
- **WHEN** a caller sets a secret key of 7 characters
- **THEN** the call fails with a secret key error

### Requirement: S3 connection details
WHEN an S3 container runs, the module SHALL give the endpoint URL `http://<host>:<mapped port>`, the region `us-east-1`, the access key, the secret key and that clients must use path-style bucket addresses.

#### Scenario: Endpoint
- **WHEN** the mapped S3 port is 49300 on a local Unix socket endpoint
- **THEN** the endpoint URL is `http://localhost:49300`

### Requirement: S3 readiness
The S3 module SHALL treat the container as ready when the S3 endpoint answers an HTTP request with a success status.

#### Scenario: Ready
- **WHEN** the server answers its health request with status 200
- **THEN** the module gives the container
