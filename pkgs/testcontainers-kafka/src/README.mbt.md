# moonrockz/testcontainers-kafka

Kafka module for Testcontainers for MoonBit. It starts one Kafka node, broker and controller in KRaft mode,
and gives its bootstrap servers.

| Package | Contents | Targets |
| --- | --- | --- |
| `moonrockz/testcontainers-kafka` | `KafkaRequest`, `KafkaConnection` | all four |
| `moonrockz/testcontainers-kafka/runtime` | `run`, `with_kafka`, `KafkaContainer` | native |

## Defaults

| Setting | Default |
| --- | --- |
| Image | `apache/kafka:4.4.0` |
| Port | `9092/tcp` (host listener) |

## Listeners

| Listener | Port | Advertised address | For |
| --- | --- | --- | --- |
| `PLAINTEXT` | 9092 | `<container host>:<mapped port>` | Clients on the test host: `bootstrap_servers` |
| `BROKER` | 9093 | `<network alias>:9093`, else the container host name | Other containers on the network: `network_bootstrap_servers` |
| `CONTROLLER` | 9094 | not advertised | The KRaft controller |

The mapped port is known only after start. So the container waits for a starter script, and the module
writes `/tc-start.sh` with `KAFKA_ADVERTISED_LISTENERS` after start and before the wait. The container is
ready when the broker logs `Kafka Server started`.

The module owns the listener, advertised listener and node role settings. `with_setting` refuses them with
`ReservedSetting`, and refuses names that do not start with `KAFKA_` with `NotKafkaSetting`.

## Use

```mbt check
///|
test "a Kafka node on a network" {
  let request = @kafka.KafkaRequest()
    .with_setting("KAFKA_NUM_PARTITIONS", "3")
    .with_network(@tc.NetworkName("tests"), @tc.NetworkAlias("kafka"))
  let connection = @kafka.KafkaConnection::for_node(
    "localhost",
    49200,
    request.network_alias(),
  )
  inspect(connection.bootstrap_servers, content="localhost:49200")
  inspect(connection.network_bootstrap_servers.unwrap(), content="kafka:9093")
}
```

On native, `with_kafka` starts the node and removes it when the body ends:

```moonbit nocheck
///|
async test "events are published" {
  @runtime.with_session(session => {
    @kafka_runtime.with_kafka(session, @kafka.KafkaRequest(), kafka => {
      let servers = kafka.bootstrap_servers() // localhost:49200
      ...
    })
  })
}
```
