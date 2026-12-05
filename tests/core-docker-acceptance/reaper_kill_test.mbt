///|
/// The program that `reaper-child` builds, relative to the tests module.
let child_program : String = "../_build/native/debug/build/moonrockz/testcontainers-tests/reaper-child/reaper-child.exe"

///|
/// Scenario "Process stops without cleanup" of core/resource-reaper: a child process starts a session and
/// a container, and is killed. Ryuk removes the container after its reconnection timeout.
async test "Process stops without cleanup" {
  @docker.with_docker("Process stops without cleanup", client => {
    if @tc.ReaperSettings::from_env(@env.get_env_var).disabled {
      println("skipped: the reaper is disabled")
      return
    }
    let _ = @process.run(
      "moon",
      ["build", "reaper-child", "--target", "native", "--quiet"],
      stdout=Discard,
    )
    let (reader, output) = @process.read_from_process()
    defer reader.close()
    let mut container_id = ""
    @async.with_task_group(group => {
      let child = @process.spawn(
        group,
        child_program,
        [],
        stdout=Shared(output),
        cancel_handler=@process.hard_cancel(),
        no_wait=true,
      )
      let line = @async.with_timeout(120000, () => reader.read_until(b"\n"))
      guard line is Some(text) else { fail("the child printed nothing") }
      let text = @utf8.decode_lossy(text).trim().to_owned()
      guard text.strip_prefix("container ") is Some(id) else {
        fail("unexpected line: \{text}")
      }
      container_id = id.to_owned()
      assert_true(container_exists(client, container_id))
      child.cancel()
    })
    // Ryuk waits 10 seconds for a new connection, and then removes the resources of the session.
    let deadline = @async.now() + 60000L
    while container_exists(client, container_id) {
      if @async.now() > deadline {
        fail("Ryuk did not remove \{container_id} in 60 seconds")
      }
      @async.sleep(1000)
    }
  })
}
