Feature: Docker endpoint
  The library finds the Docker Engine API endpoint in the order of the other Testcontainers languages:
  DOCKER_HOST, then docker.host in ~/.testcontainers.properties, then the default Unix sockets.

  Background:
    Given the home folder is "/home/tester"

  Scenario: DOCKER_HOST wins
    Given the variable "DOCKER_HOST" is "unix:///tmp/docker.sock"
    And the properties file sets "docker.host" to "tcp://10.0.0.5:2375"
    When the library looks for a Docker endpoint
    Then the endpoint is "unix:///tmp/docker.sock"

  Scenario: Properties file before default sockets
    Given the properties file sets "docker.host" to "tcp://10.0.0.5:2375"
    And the socket "/var/run/docker.sock" exists
    When the library looks for a Docker endpoint
    Then the endpoint is "tcp://10.0.0.5:2375"

  Scenario: Default socket
    Given the socket "/home/tester/.docker/run/docker.sock" exists
    When the library looks for a Docker endpoint
    Then the endpoint is "unix:///home/tester/.docker/run/docker.sock"

  Scenario: Unsupported scheme
    Given the variable "DOCKER_HOST" is "npipe:////./pipe/docker_engine"
    When the library looks for a Docker endpoint
    Then the library stops with an unsupported-endpoint error that names "npipe:////./pipe/docker_engine"

  Scenario: TLS requested
    Given the variable "DOCKER_HOST" is "tcp://10.0.0.5:2376"
    And the variable "DOCKER_TLS_VERIFY" is "1"
    When the library looks for a Docker endpoint
    Then the library stops with an unsupported-endpoint error that says "TLS is not supported"

  Scenario: Malformed endpoint
    Given the variable "DOCKER_HOST" is "tcp://10.0.0.5"
    When the library looks for a Docker endpoint
    Then the library stops with an endpoint parse error that names "tcp://10.0.0.5" and says "the port is missing"

  Scenario: Nothing found
    When the library looks for a Docker endpoint
    Then the library stops with a Docker-not-available error that lists:
      """
      DOCKER_HOST
      ~/.testcontainers.properties (docker.host)
      /var/run/docker.sock
      /home/tester/.docker/run/docker.sock
      /home/tester/.docker/desktop/docker.sock
      """

  Scenario: Override
    Given the variable "TESTCONTAINERS_HOST_OVERRIDE" is "192.168.1.20"
    When the library gives the container host for "tcp://10.0.0.5:2375"
    Then the container host is "192.168.1.20"

  Scenario: TCP endpoint
    When the library gives the container host for "tcp://10.0.0.5:2375"
    Then the container host is "10.0.0.5"

  Scenario: Unix socket
    When the library gives the container host for "unix:///var/run/docker.sock"
    Then the container host is "localhost"
