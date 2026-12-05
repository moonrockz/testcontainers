///|
/// Raised when the resource reaper cannot start.
#derive(Debug)
pub(all) suberror ReaperError {
  /// Ryuk did not start or did not acknowledge the filter. `message` says what failed and how to disable
  /// the reaper.
  ReaperFailed(message~ : String)
}

///|
/// The text that each reaper error ends with.
pub let reaper_hint : String = "Set TESTCONTAINERS_RYUK_DISABLED=true to run without the resource reaper."

///|
/// A running Ryuk container and the open connection that keeps the session filter registered.
pub struct Reaper {
  priv client : DockerClient
  priv container_id : String
  priv connection : @socket.Tcp
  priv mut closed : Bool
}

///|
/// The identifier of the Ryuk container.
pub fn Reaper::container_id(self : Reaper) -> String {
  self.container_id
}

///|
/// Closes the connection and removes the Ryuk container. The session removed its resources before.
pub async fn Reaper::close(self : Reaper) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  self.connection.close()
  remove_container(self.client, self.container_id)
}

///|
/// The labels of the Ryuk container. It has no session label, so that it does not remove itself.
fn reaper_labels() -> Array[(String, String)] {
  [
    (@tc.base_label, "true"),
    ("org.testcontainers.lang", "moonbit"),
    ("org.testcontainers.ryuk", "true"),
  ]
}

///|
/// Connects to Ryuk, sends the filter line and waits for `ACK`. Ryuk can need a moment to listen, so a
/// failed connect is tried again until the time ends.
async fn register_filter(
  host : String,
  port : Int32,
  session_id : String,
) -> @socket.Tcp {
  let mut last_error = ""
  while true {
    let tcp = @socket.Tcp::connect_to_host(host, port=port.to_uint16()) catch {
      error => {
        last_error = error.to_string()
        @async.sleep(100)
        continue
      }
    }
    try {
      tcp.write(@utf8.encode(@tc.ryuk_filter_line(session_id)))
      match tcp.read_until(b"\n") {
        Some(line) if @utf8.decode_lossy(line).trim() == "ACK" => return tcp
        Some(line) =>
          raise ReaperFailed(
            message="Ryuk answered \"\{@utf8.decode_lossy(line).trim()}\" in place of ACK. \{reaper_hint}",
          )
        None => {
          // Ryuk closed the connection before it listens for filters: try again.
          last_error = "the connection closed"
          tcp.close()
          @async.sleep(100)
        }
      }
    } catch {
      ReaperFailed(..) as error => {
        tcp.close()
        raise error
      }
      error => {
        last_error = error.to_string()
        tcp.close()
        @async.sleep(100)
      }
    }
  }
  raise ReaperFailed(message="\{last_error}. \{reaper_hint}")
}

///|
/// Starts Ryuk for a session and registers the label filter of the session. `port` and `ack_timeout_ms`
/// exist for tests; the defaults are those of Ryuk.
pub async fn start_reaper(
  client : DockerClient,
  session_id : String,
  settings : @tc.ReaperSettings,
  port~ : @tc.ExposedPort = @tc.ExposedPort::parse("8080") catch {
    _ => panic()
  },
  ack_timeout_ms~ : Int32 = 10000,
) -> Reaper {
  let mut created : String? = None
  try {
    ensure_image(client, settings.image, IfMissing)
    let response = client.send(
      @engine.container_create({
        image: settings.image.to_string(),
        cmd: None,
        entrypoint: None,
        env: [],
        labels: reaper_labels(),
        exposed_ports: [port.to_string()],
        binds: ["\{settings.socket_path}:/var/run/docker.sock"],
        privileged: settings.privileged,
        network: None,
        healthcheck: None,
        auto_remove: true,
      }),
    )
    @engine.expect_status(response, "create Ryuk container", [201])
    let id = @engine.decode_id(response, "create Ryuk container")
    created = Some(id)
    let started = client.send(@engine.container_start(id))
    @engine.expect_status(started, "start Ryuk container", [204, 304])
    let inspect = inspect_container(client, id)
    let host_port = match
      inspect.ports.iter().find_first(entry => entry.0 == port.to_string()) {
      Some((_, bindings)) if !bindings.is_empty() => bindings[0].host_port
      _ =>
        raise ReaperFailed(message="Ryuk has no published port. \{reaper_hint}")
    }
    let connection = @async.with_timeout(
      ack_timeout_ms,
      () => register_filter(client.host, host_port, session_id),
      error=ReaperFailed(
        message="Ryuk did not acknowledge the filter in \{ack_timeout_ms} ms. \{reaper_hint}",
      ),
    )
    { client, container_id: id, connection, closed: false, }
  } catch {
    error => {
      if created is Some(id) {
        @async.protect_from_cancel(() => {
          remove_container(client, id) catch {
            _ => ()
          }
        })
      }
      match error {
        ReaperFailed(..) => raise error
        other =>
          raise ReaperFailed(
            message="Ryuk did not start: \{failure_message(other)}. \{reaper_hint}",
          )
      }
    }
  }
}
