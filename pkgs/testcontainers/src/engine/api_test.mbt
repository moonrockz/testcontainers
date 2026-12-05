///|
fn json_response(status : Int32, body : String) -> @engine.HttpResponse {
  @engine.HttpResponse(
    status,
    [("Content-Type", "application/json")],
    @utf8.encode(body),
  )
}

///|
/// A container inspect answer that Docker 29.3.1 gave, with the fields that the library reads.
let recorded_inspect : String =
  #|{"Id":"a207513a00860e0da2224e5c21e27687759e02e0460bfad241e4de0985c63334",
  #| "Name":"/clever_carson",
  #| "State":{"Status":"running","Running":true,"Paused":false,"Restarting":false,"OOMKilled":false,
  #|  "Dead":false,"Pid":629,"ExitCode":0,"Error":"","StartedAt":"2026-12-05T04:20:35.561003834Z",
  #|  "FinishedAt":"0001-01-01T00:00:00Z"},
  #| "NetworkSettings":{"Ports":{"80/tcp":[{"HostIp":"0.0.0.0","HostPort":"52396"},
  #|  {"HostIp":"::","HostPort":"52396"}],"443/tcp":null},
  #|  "Networks":{"bridge":{"IPAddress":"172.17.0.2","Aliases":null}}}}

///|
test "decode a recorded container inspect" {
  let inspect = @engine.decode_container_inspect(
    json_response(200, recorded_inspect),
  )
  assert_eq(inspect.name, "/clever_carson")
  assert_eq(inspect.status, "running")
  assert_true(inspect.running)
  assert_eq(inspect.exit_code, 0)
  assert_eq(inspect.health, None)
  let ports = inspect.ports.filter(p => p.0 == "80/tcp")
  assert_eq(ports[0].1, [
    { host_ip: "0.0.0.0", host_port: 52396, },
    { host_ip: "::", host_port: 52396, },
  ])
  assert_eq(inspect.ports.filter(p => p.0 == "443/tcp")[0].1, [])
  assert_eq(inspect.networks, [("bridge", "172.17.0.2")])
}

///|
test "decode health and exit state" {
  let body =
    #|{"Id":"x","Name":"/n","State":{"Status":"exited","Running":false,"ExitCode":3,
    #| "Health":{"Status":"unhealthy","FailingStreak":3}},"NetworkSettings":{}}
  let inspect = @engine.decode_container_inspect(json_response(200, body))
  assert_false(inspect.running)
  assert_eq(inspect.exit_code, 3)
  assert_eq(inspect.health, Some("unhealthy"))
}

///|
test "malformed inspect" {
  let result : Result[_, @engine.EngineError] = Ok(
    @engine.decode_container_inspect(json_response(200, "{\"Id\":1}")),
  ) catch {
    e => Err(e)
  }
  assert_true(result is Err(MalformedEngineResponse(..)))
  let not_json : Result[_, @engine.EngineError] = Ok(
    @engine.decode_container_inspect(json_response(200, "<html>")),
  ) catch {
    e => Err(e)
  }
  assert_true(not_json is Err(MalformedEngineResponse(..)))
}

///|
test "decode a recorded create answer" {
  let body = "{\"Id\":\"a207513a00860e0da2224e5c21e27687759e02e0460bfad241e4de0985c63334\",\"Warnings\":[]}"
  assert_eq(
    @engine.decode_id(json_response(201, body), "create container"),
    "a207513a00860e0da2224e5c21e27687759e02e0460bfad241e4de0985c63334",
  )
}

///|
test "decode exec inspect" {
  let done = @engine.decode_exec_inspect(
    json_response(200, "{\"Running\":false,\"ExitCode\":2,\"Pid\":0}"),
  )
  assert_eq(done, { running: false, exit_code: Some(2), })
  let running = @engine.decode_exec_inspect(
    json_response(200, "{\"Running\":true,\"ExitCode\":null}"),
  )
  assert_eq(running, { running: true, exit_code: None, })
}

///|
test "recorded error body gives the Docker message" {
  let response = json_response(404, "{\"message\":\"No such container: nope\"}")
  assert_eq(@engine.error_message(response), "No such container: nope")
  let result : Result[_, @engine.EngineError] = Ok(
    @engine.expect_status(response, "inspect container", [200]),
  ) catch {
    e => Err(e)
  }
  assert_eq(
    result,
    Err(
      EngineStatus(
        operation="inspect container",
        status=404,
        message="No such container: nope",
      ),
    ),
  )
  assert_eq(
    @engine.error_message(@engine.HttpResponse(500, [], b"plain failure\n")),
    "plain failure",
  )
}

///|
test "pull progress with a recorded error" {
  let progress = json_response(
    200, "{\"status\":\"Pulling from acme/x\",\"id\":\"1\"}\n{\"message\":\"pull access denied for acme/does-not-exist, repository does not exist or may require 'docker login'\"}\n{\"errorDetail\":{\"message\":\"denied\"},\"error\":\"denied\"}\n",
  )
  let result : Result[_, @engine.EngineError] = Ok(
    @engine.check_pull_progress(progress, "acme/does-not-exist:1"),
  ) catch {
    e => Err(e)
  }
  assert_eq(
    result,
    Err(PullFailed(image="acme/does-not-exist:1", message="denied")),
  )
  @engine.check_pull_progress(
    json_response(200, "{\"status\":\"Download complete\"}\n\n"),
    "alpine:3.22",
  )
}

///|
test "request paths use API v1.44" {
  assert_eq(@engine.ping().target, "/v1.44/_ping")
  assert_eq(
    @engine.image_pull("ghcr.io/acme/app", "1.0").target,
    "/v1.44/images/create?fromImage=ghcr.io%2Facme%2Fapp&tag=1.0",
  )
  assert_eq(
    @engine.image_pull("postgres", "sha256:abc").target,
    "/v1.44/images/create?fromImage=postgres&tag=sha256%3Aabc",
  )
  assert_eq(
    @engine.container_remove("c1").target,
    "/v1.44/containers/c1?force=true&v=true",
  )
  assert_eq(
    @engine.container_stop("c1", 10).target,
    "/v1.44/containers/c1/stop?t=10",
  )
  let put = @engine.archive_put("c1", b"tar")
  assert_eq(put.verb, Put)
  assert_eq(put.content_type, Some("application/x-tar"))
}

///|
test "container create body" {
  let request = @engine.container_create({
    image: "postgres:18-alpine",
    cmd: Some(["postgres", "-c", "fsync=off"]),
    entrypoint: None,
    env: ["POSTGRES_PASSWORD=test"],
    labels: [("org.testcontainers", "true")],
    exposed_ports: ["5432/tcp"],
    binds: [],
    privileged: false,
    network: Some({ network: "net1", aliases: ["db"], }),
    healthcheck: Some({ command: ["pg_isready"], interval_ms: 500, retries: 3, }),
    auto_remove: false,
  })
  assert_eq(request.target, "/v1.44/containers/create")
  guard request.body is Some(body) else { fail("no body") }
  let json = @json.parse(@utf8.decode_lossy(body))
  guard json
    is {
      "Image": "postgres:18-alpine",
      "Cmd": ["postgres", "-c", "fsync=off"],
      "Env": ["POSTGRES_PASSWORD=test"],
      "Labels": { "org.testcontainers": "true", .. },
      "ExposedPorts": { "5432/tcp": { }, .. },
      "HostConfig": {
        "PortBindings": {
          "5432/tcp": [{ "HostIp": "", "HostPort": "", .. }],
          ..
        },
        "Privileged": False,
        ..
      },
      "NetworkingConfig": {
        "EndpointsConfig": { "net1": { "Aliases": ["db"], .. }, .. },
        ..
      },
      ..
    } else {
    fail("unexpected body: \{json.stringify()}")
  }
  assert_true(json is { "Entrypoint"? : None, .. })
  guard json is { "Healthcheck": health, .. } else { fail("no Healthcheck") }
  assert_eq(
    health.stringify(),
    "{\"Test\":[\"CMD\",\"pg_isready\"],\"Interval\":500000000,\"Retries\":3}",
  )
  guard json is { "Healthcheck": health, .. } else { fail("no Healthcheck") }
  assert_eq(
    health.stringify(),
    "{\"Test\":[\"CMD\",\"pg_isready\"],\"Interval\":500000000,\"Retries\":3}",
  )
}

///|
test "exec and network bodies" {
  guard @engine.exec_create("c1", ["pg_isready"]).body is Some(exec) else {
    fail("no body")
  }
  assert_true(
    @json.parse(@utf8.decode_lossy(exec))
    is { "Cmd": ["pg_isready"], "AttachStdout": True, "Tty": False, .. },
  )
  guard @engine.network_create("tc-net", [("org.testcontainers", "true")]).body
    is Some(network) else {
    fail("no body")
  }
  assert_true(
    @json.parse(@utf8.decode_lossy(network))
    is {
      "Name": "tc-net",
      "Driver": "bridge",
      "Labels": { "org.testcontainers": "true", .. },
      ..
    },
  )
  assert_eq(@engine.query_escape("a b/ü"), "a%20b%2F%C3%BC")
}
