///|
test "bucket name rules" {
  for good in ["abc", "uploads", "my.bucket-1", "a".repeat(63)] {
    assert_eq(@s3.BucketName(good).to_string(), good)
  }
  for
    bad in [
      "Uploads_1",
      "ab",
      "a".repeat(64),
      "-abc",
      "abc-",
      "a..b",
      "192.168.1.1",
      "xn--abc",
      "sthree-abc",
      "abc-s3alias",
      "abc--ol-s3",
    ] {
    let result : Result[@s3.BucketName, @s3.BucketNameError] = Ok(
      @s3.BucketName(bad),
    ) catch {
      e => Err(e)
    }
    guard result is Err(InvalidBucketName(name~, ..)) else { fail(bad) }
    assert_eq(name, bad)
  }
}

///|
test "credential rules" {
  let short : Result[@s3.SecretKey, @s3.CredentialError] = Ok(
    @s3.SecretKey("1234567"),
  ) catch {
    e => Err(e)
  }
  assert_eq(short, Err(SecretKeyTooShort(7)))
  assert_eq(@s3.SecretKey("12345678").to_string(), "12345678")
  let access : Result[@s3.AccessKey, @s3.CredentialError] = Ok(
    @s3.AccessKey("ab"),
  ) catch {
    e => Err(e)
  }
  assert_eq(access, Err(AccessKeyTooShort(2)))
}

///|
test "S3Mock initial buckets" {
  let request = @s3.S3MockRequest().with_initial_buckets([
    @s3.BucketName("uploads"),
    @s3.BucketName("reports"),
    @s3.BucketName("uploads"),
  ])
  let container = @s3.S3Request::container_request(request)
  let env = container.env().to_owned().map(e => (e.0.to_string(), e.1))
  assert_eq(env, [(@s3.s3mock_initial_buckets_variable, "uploads,reports")])
  assert_eq(container.exposed_ports()[0].to_string(), "9090/tcp")
}

///|
test "RustFS credentials" {
  let request = @s3.RustFsRequest().with_credentials(
    @s3.AccessKey("tester"),
    @s3.SecretKey("tester-secret"),
  )
  let container = @s3.S3Request::container_request(request)
  let env = container.env().to_owned().map(e => (e.0.to_string(), e.1))
  assert_eq(env, [
    ("RUSTFS_ACCESS_KEY", "tester"),
    ("RUSTFS_SECRET_KEY", "tester-secret"),
  ])
  assert_eq(@s3.S3Request::access_key(request), "tester")
  assert_eq(container.exposed_ports()[0].to_string(), "9000/tcp")
  guard container.effective_wait().unwrap().checks() is [Http(path~, ..)] else {
    fail("expected one HTTP check")
  }
  assert_eq(path.to_string(), "/health/ready")
}

///|
test "endpoint" {
  let connection : @s3.S3Connection = {
    host: "localhost",
    port: 49300,
    region: @s3.region,
    access_key: "test",
    secret_key: "test-secret",
    path_style: true,
  }
  assert_eq(connection.endpoint_url(), "http://localhost:49300")
}
