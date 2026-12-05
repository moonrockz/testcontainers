///|
/// Starts a session with the reaper and one container, prints `container <id>`, and waits. The reaper test
/// kills this process, so the session never ends by itself.
async fn main {
  let session = @runtime.Session::start()
  let request = @tc.ContainerRequest::from_image("alpine:3.22").with_command(
    @tc.CommandLine(["sleep", "300"]),
  )
  let container = @runtime.Container::start(session, request)
  // A direct write: println output can stay in a buffer when stdout is a pipe.
  @stdio.stdout.write(@utf8.encode("container \{container.id()}\n"))
  @async.sleep(300000)
}
