///|
/// Runs `body` in a session, or skips when no Docker Engine answers.
async fn in_session(
  name : String,
  body : async (@runtime.Session) -> Unit,
) -> Unit {
  @docker.with_docker(name, client => {
    let session = @runtime.Session::open(client)
    defer @async.protect_from_cancel(() => session.close() catch { _ => () })
    body(session)
  })
}

///|
async test "README names the default images" {
  let module_path = "../pkgs/testcontainers-s3/README.mbt.md"
  let package_path = "../pkgs/testcontainers-s3/src/README.mbt.md"
  for path in [module_path, package_path] {
    let file = @fs.open(path, mode=ReadOnly)
    defer file.close()
    let readme = @utf8.decode_lossy(file.read_all())
    for image in [@s3.default_s3mock_image, @s3.default_rustfs_image] {
      assert_eq(@support.readme_image_mismatch(readme, image), None, msg=path)
    }
  }
  // The package README, which `mbt check` compiles, and the module README must stay the same.
  let module_readme = @fs.open(module_path, mode=ReadOnly)
  defer module_readme.close()
  let package_readme = @fs.open(package_path, mode=ReadOnly)
  defer package_readme.close()
  assert_true(module_readme.read_all() == package_readme.read_all())
}

///|
async test "Default backend" {
  in_session("Default backend", session => {
    @s3_runtime.with_s3(session, @s3.S3MockRequest(), s3 => {
      let connection = s3.connection()
      // ListBuckets: S3Mock accepts requests without a signature.
      let response = @runtime.http_get(connection.host, connection.port, "/")
      assert_eq(response.status(), 200)
      assert_true(response.text().contains("ListAllMyBucketsResult"))
      assert_eq(connection.region, "us-east-1")
      assert_true(connection.path_style)
      assert_eq(
        s3.endpoint_url(),
        "http://\{connection.host}:\{connection.port}",
      )
    })
  })
}

///|
async test "Buckets exist" {
  in_session("Buckets exist", session => {
    let request = @s3.S3MockRequest().with_initial_buckets([
      @s3.BucketName("uploads"),
      @s3.BucketName("reports"),
    ])
    @s3_runtime.with_s3(session, request, s3 => {
      let connection = s3.connection()
      for bucket in ["uploads", "reports"] {
        // HeadBucket
        let response = @runtime.http_request(
          connection.host,
          connection.port,
          Head,
          "/\{bucket}",
        )
        assert_eq(response.status(), 200, msg=bucket)
      }
    })
  })
}

///|
async test "RustFS checks credentials" {
  in_session("RustFS checks credentials", session => {
    let request = @s3.RustFsRequest().with_credentials(
      @s3.AccessKey("tester"),
      @s3.SecretKey("tester-secret"),
    )
    @s3_runtime.with_s3(session, request, s3 => {
      let connection = s3.connection()
      assert_eq(connection.access_key, "tester")
      assert_eq(connection.secret_key, "tester-secret")
      let health = @runtime.http_get(
        connection.host,
        connection.port,
        "/health",
      )
      assert_eq(health.status(), 200)
      // A request without a signature is refused, so the server checks credentials.
      let unsigned = @runtime.http_get(connection.host, connection.port, "/")
      assert_true(
        unsigned.status() == 403 || unsigned.status() == 400,
        msg="status \{unsigned.status()}",
      )
    })
  })
}
