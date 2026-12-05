# moonrockz/testcontainers-s3

S3 module for Testcontainers for MoonBit. It starts an S3-compatible server for a test and gives the
endpoint, the region and the credentials.

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers-s3` | `S3MockRequest`, `RustFsRequest`, `BucketName`, `AccessKey`, `SecretKey`, `S3Connection` | all four |
| `moonrockz/testcontainers-s3/runtime` | `run`, `with_s3`, `S3Container` | native |

## Backends

| Backend | Image | Port | Use it for |
| --- | --- | --- | --- |
| S3Mock (default) | `adobe/s3mock:4.12.4` | `9090/tcp` | Most tests. It accepts any credentials and creates initial buckets. |
| RustFS | `rustfs/rustfs:1.0.7` | `9000/tcp` | Tests that need the server to check credentials |

MinIO stopped publishing free community images in October 2025, so the module does not use it.

Initial buckets exist only on `S3MockRequest`: on RustFS they need signed S3 requests, which the module
does not send. S3Mock is ready when `GET /` succeeds; RustFS is ready when `GET /health/ready` succeeds:
`/health` succeeds before the S3 API can answer, and `/health/ready` waits for its storage and IAM.

## Connection

`S3Connection` gives the endpoint URL `http://<host>:<mapped port>`, the region `us-east-1`, the access key
and the secret key. Clients must use path-style addresses (`http://host:port/bucket/key`). The default
credentials are `test` and `test-secret`; RustFS checks the credentials of `with_credentials`.

## Use

```mbt check
///|
test "an S3Mock request with buckets" {
  let request = @s3.S3MockRequest().with_initial_buckets([
    @s3.BucketName("uploads"),
    @s3.BucketName("reports"),
  ])
  inspect(request.buckets().length(), content="2")
  let invalid : Result[@s3.BucketName, @s3.BucketNameError] = Ok(
    @s3.BucketName("Uploads_1"),
  ) catch {
    e => Err(e)
  }
  assert_true(invalid is Err(InvalidBucketName(name="Uploads_1", ..)))
}

///|
test "a RustFS request with credentials" {
  let request = @s3.RustFsRequest().with_credentials(
    @s3.AccessKey("tester"),
    @s3.SecretKey("tester-secret"),
  )
  inspect(@s3.S3Request::access_key(request), content="tester")
}
```

On native, `with_s3` starts the container and removes it when the body ends:

```moonbit nocheck
///|
async test "upload a report" {
  @runtime.with_session(session => {
    let request = @s3.S3MockRequest().with_initial_buckets([
      @s3.BucketName("reports"),
    ])
    @s3_runtime.with_s3(session, request, s3 => {
      let endpoint = s3.endpoint_url() // http://localhost:49300
      ...
    })
  })
}
```
