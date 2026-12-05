///|
/// Whether the Docker Engine still has the network.
async fn network_exists(client : @runtime.DockerClient, id : String) -> Bool {
  let response = client.send({
    verb: Get,
    target: "/\{@engine.api_version}/networks/\{id}",
    body: None,
    content_type: None,
  })
  response.status() != 404
}

///|
async test "A group with a database" {
  in_session("A group with a database", session => {
    let group = @runtime.ContainerGroup::create(session)
    let network = group.network().name()
    let database = group.start(
      shell("sleep 60").with_network(network, aliases=[@tc.NetworkAlias("db")]),
    )
    let server = group.start(shell("sleep 60").with_network(network))
    let found = server.exec(@tc.CommandLine(["getent", "hosts", "db"]))
    assert_eq(found.exit_code, 0, msg=found.stderr)
    assert_eq(group.containers().length(), 2)
    group.stop()
    group.stop()
    let client = session.client()
    assert_false(container_exists(client, server.id()))
    assert_false(container_exists(client, database.id()))
    assert_false(network_exists(client, group.network().id()))
  })
}

///|
async test "A failed start stops the group" {
  in_session("A failed start stops the group", session => {
    let group = @runtime.ContainerGroup::create(session)
    let network = group.network().name()
    let database = group.start(shell("sleep 60").with_network(network))
    let broken = shell("exit 3")
      .with_network(network)
      .with_wait(
        @tc.WaitStrategy::log_message("never", timeout=@tc.Duration::seconds(5)),
      )
    let result : Result[@runtime.Container, Error] = Ok(group.start(broken)) catch {
      e => Err(e)
    }
    guard result is Err(@runtime.NotReady(..)) else {
      fail("expected a not-ready error")
    }
    assert_true(group.is_stopped())
    let client = session.client()
    assert_false(container_exists(client, database.id()))
    assert_false(network_exists(client, group.network().id()))
  })
}

///|
async test "A stopped group starts no container" {
  in_session("A stopped group starts no container", session => {
    let group = @runtime.ContainerGroup::create(session)
    group.stop()
    assert_true(group.is_stopped())
    // The request does not use the removed network, so only the group can refuse it.
    let result : Result[@runtime.Container, Error] = Ok(
      group.start(shell("sleep 60")),
    ) catch {
      e => Err(e)
    }
    guard result is Err(@runtime.GroupStopped) else {
      fail("expected GroupStopped")
    }
    assert_eq(group.containers().length(), 0)
  })
}
