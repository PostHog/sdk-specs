@private @canonical_behavior @acceptance @session_replay_network_timing @client
Feature: Session Replay Network Timing
  Acceptance tests for the canonical client-side network request timing capture in mobile session
  replay across PostHog SDKs that own session replay capture and hook into an HTTP client.

  Background:
    Given a fresh SDK acceptance test harness
    And persistent storage is empty
    And the mock PostHog server is reset

  # Requirement: Network timing wire format

  Scenario: Completed HTTP request is delivered as an rrweb network plugin item
    Given the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing enabled, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request with no body to "https://api.example.com/items?page=2" through the hooked HTTP client
    And the server responds 120 ms later with status 200 and a 512-byte body
    And the SDK flushes
    Then the mock PostHog server should receive a "$snapshot" event with "$snapshot_source" equal to "mobile"
    And the snapshot data should contain an rrweb event with "type" 6 and "data.plugin" equal to "rrweb/network@1"
    And "data.payload.requests" should contain 1 item with:
      | field          | value                                 |
      | name           | https://api.example.com/items?page=2  |
      | method         | GET                                   |
      | responseStatus | 200                                   |
      | timestamp      | 1760000000000                         |
      | duration       | 120                                   |
      | initiatorType  | fetch                                 |
      | entryType      | resource                              |
      | transferSize   | 512                                   |

  Scenario: Outer rrweb event timestamp is the request start or end while item timestamp is the start
    Given the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing enabled, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request with no body to "https://api.example.com/items" through the hooked HTTP client
    And the server responds 120 ms later at epoch time 1760000000120 ms with status 200 and a 512-byte body
    And the SDK flushes
    Then the delivered "rrweb/network@1" event should have outer "timestamp" equal to 1760000000000 or 1760000000120
    And the recorded request item should have "timestamp" equal to 1760000000000

  Scenario: Request and response headers and bodies are omitted from network timing items
    Given the SDK is initialized with token "test-token", local network timing enabled, no other network capture enabled, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request to "https://api.example.com/login" with header "Authorization" set to "Bearer secret-auth-token" and JSON body "{\"password\":\"secret-req-body\"}" through the hooked HTTP client
    And the server responds with status 200, header "X-Reply-Secret" set to "secret-res-header", and JSON body "{\"token\":\"secret-res-body\"}"
    And the SDK flushes
    Then the delivered "rrweb/network@1" payload should contain 1 item with "name" equal to "https://api.example.com/login" and "method" equal to "POST"
    And the recorded request item should contain no header fields and no body fields
    And no delivered "$snapshot" event should contain "secret-auth-token", "secret-req-body", "secret-res-header", or "secret-res-body"

  # Requirement: Capture gates

  Scenario: Request is recorded when local option, remote value, and active session replay are all on
    Given the application is in the foreground
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/items" through the hooked HTTP client and receives status 200 with a 512-byte body
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/items"

  Scenario: Omitted local network timing option defaults to on
    Given the SDK is initialized with token "test-token", no explicit local network timing option, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/default-on" through the hooked HTTP client and receives status 200 with a 512-byte body
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/default-on"

  Scenario: Local network timing option set to false prevents capture when remote value is true
    Given the SDK is initialized with token "test-token", local network timing set to false, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/local-off" through the hooked HTTP client and receives status 200 with a 512-byte body
    And the SDK flushes
    Then session recording should be active
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/local-off"

  Scenario: Remote network timing value set to false prevents capture even when local option is explicitly true
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to false, and session recording active
    When the app sends a "GET" request to "https://api.example.com/remote-off" through the hooked HTTP client and receives status 200 with a 512-byte body
    And the SDK flushes
    Then session recording should be active
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/remote-off"

  Scenario: Sampled-out inactive session replay prevents network timing capture
    Given the SDK is initialized with token "test-token", local network timing set to true, and session replay enabled locally
    And the remote config sets "capturePerformance" to true and the recording sample rate to 0.0
    When the app sends a "GET" request to "https://api.example.com/sampled-out" through the hooked HTTP client and receives status 200 with a 512-byte body
    And the SDK flushes
    Then session recording should not be active
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/sampled-out"

  Scenario: Stopped session replay prevents network timing capture
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before-stop" through the hooked HTTP client and receives status 200
    When session recording is stopped
    And the app sends a "GET" request to "https://api.example.com/after-stop" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before-stop"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after-stop"

  Scenario: Remote config reload setting network timing to false stops recording subsequent requests
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before-reload" through the hooked HTTP client and receives status 200
    When a remote config reload arrives with "capturePerformance" set to false
    And the app sends a "GET" request to "https://api.example.com/after-reload" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before-reload"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after-reload"

  Scenario: Remote config reload setting network timing to true starts recording subsequent requests
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to false, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before-reload" through the hooked HTTP client and receives status 200
    When a remote config reload arrives with "capturePerformance" set to true
    And the app sends a "GET" request to "https://api.example.com/after-reload" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/before-reload"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/after-reload"

  Scenario: Turning local network timing on while replay records takes effect without a config reload, where the SDK offers it
    Given an SDK that allows changing the local network timing option while initialized, where the SDK offers it
    And the SDK is initialized with token "test-token", local network timing set to false, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/while-local-off" through the hooked HTTP client and receives status 200
    When the app sets the local network timing option to true without reloading remote config or restarting session recording
    And the app sends a "GET" request to "https://api.example.com/while-local-on" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/while-local-off"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/while-local-on"

  Scenario: Gate closing while a request is in flight prevents recording that request
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/completed-first" through the hooked HTTP client and receives status 200
    And the app starts an in-flight "GET" request to "https://api.example.com/in-flight" through the hooked HTTP client
    When a remote config reload arrives with "capturePerformance" set to false while "https://api.example.com/in-flight" is still running
    And the in-flight request to "https://api.example.com/in-flight" completes with status 200 while "capturePerformance" is still false
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/completed-first"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/in-flight"

  Scenario: Gate closing and reopening before a late record drops the request whose end was not visible, where the SDK offers it
    Given an SDK whose HTTP hook cannot see the end of a request and records completed requests later, where the SDK offers it
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app starts a "GET" request whose end is not visible to the hook to "https://api.example.com/first" while all three capture gates are open
    When a gate closes and opens again while "https://api.example.com/first" completes
    And the app sends a "GET" request whose end is visible to the hook to "https://api.example.com/second" and receives status 200
    And the SDK processes any pending late network records and flushes
    Then no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/first"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/second"

  Scenario: A request starts while session replay is explicitly stopped
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app calls "stopSessionRecording()"
    When the app starts an in-flight "GET" request to "https://api.example.com/private?token=abc" through the hooked HTTP client
    And the app calls "startSessionRecording()" so session recording becomes active before that request completes
    And the in-flight request to "https://api.example.com/private?token=abc" completes with status 200
    And the app sends a "GET" request to "https://api.example.com/after-restart" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then session recording should be active
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/private?token=abc"
    And no delivered "$snapshot" event should contain "token=abc"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/after-restart"

  Scenario: Session replay is explicitly stopped while a request is running
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app starts an in-flight "GET" request to "https://api.example.com/private?token=abc" through the hooked HTTP client
    When the app calls "stopSessionRecording()" and then "startSessionRecording()" while "https://api.example.com/private?token=abc" is still running
    And the in-flight request to "https://api.example.com/private?token=abc" completes with status 200
    And the app sends a "GET" request to "https://api.example.com/after-restart" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then session recording should be active
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/private?token=abc"
    And no delivered "$snapshot" event should contain "token=abc"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/after-restart"

  Scenario: Request starting while the user is opted out is not recorded when optIn runs before completion
    Given the SDK is initialized with token "test-token", the user opted out, local network timing set to true, and remote config "capturePerformance" set to true
    When the app starts an in-flight "GET" request to "https://api.example.com/started-opted-out" through the hooked HTTP client
    And "optIn()" is called and session recording becomes active before that request completes
    And the in-flight request to "https://api.example.com/started-opted-out" completes with status 200
    And the SDK flushes
    Then session recording should be active
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/started-opted-out"

  Scenario: Only a request started after optIn is recorded when an earlier request was already running
    Given the SDK is initialized with token "test-token", the user opted out, local network timing set to true, and remote config "capturePerformance" set to true
    And the app starts an in-flight "GET" request to "https://api.example.com/request-a" through the hooked HTTP client
    When "optIn()" is called and session recording becomes active
    And the app sends a "GET" request to "https://api.example.com/request-b" through the hooked HTTP client and receives status 200
    And the in-flight request to "https://api.example.com/request-a" then completes with status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/request-b"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/request-a"

  Scenario: Request starting before setup with a stored opt-out is dropped even after optIn
    Given persistent storage records that the user is opted out
    And the app starts an in-flight "GET" request to "https://api.example.com/request-a" through the hooked HTTP client before "setup()" runs
    When "setup()" runs with token "test-token", local network timing set to true, and remote config "capturePerformance" set to true
    And "optIn()" is called and session recording becomes active
    And the app sends a "GET" request to "https://api.example.com/request-b" through the hooked HTTP client and receives status 200
    And the pre-setup request to "https://api.example.com/request-a" then completes with status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/request-b"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/request-a"

  Scenario: Request starting before setup when configuration starts opted out is dropped even after optIn
    Given persistent storage contains no stored opt-out state
    And the app starts an in-flight "GET" request to "https://api.example.com/request-a" through the hooked HTTP client before "setup()" runs
    When "setup()" runs with token "test-token", initial opt-out enabled in config, local network timing set to true, and remote config "capturePerformance" set to true
    And "optIn()" is called and session recording becomes active
    And the app sends a "GET" request to "https://api.example.com/request-b" through the hooked HTTP client and receives status 200
    And the pre-setup request to "https://api.example.com/request-a" then completes with status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/request-b"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/request-a"

  Scenario: Request completing while capture is paused in the background is dropped or omits duration, where the SDK offers it
    Given an SDK that pauses network timing capture while the application is in the background, where the SDK offers it
    And the application is in the foreground
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app starts an in-flight "GET" request to "https://api.example.com/background-finish" through the hooked HTTP client
    And the application moves to the background
    And the in-flight request to "https://api.example.com/background-finish" completes with status 200 while capture is paused
    And the application returns to the foreground
    And the app sends a "GET" request to "https://api.example.com/foreground-control" through the hooked HTTP client and receives status 200 after 120 ms
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/foreground-control" with "duration" equal to 120
    And "https://api.example.com/background-finish" should either have no "rrweb/network@1" item or have 1 item that omits the "duration" field

  # Requirement: Remote network timing value

  Scenario: Remote capturePerformance boolean true enables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, and session recording active
    And the remote config sets "capturePerformance" to boolean true
    When the app sends a "GET" request to "https://api.example.com/bool-true" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/bool-true"

  Scenario: Remote capturePerformance object with network_timing true enables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, and session recording active
    And the remote config sets "capturePerformance" to JSON '{"network_timing": true, "web_vitals": false}'
    When the app sends a "GET" request to "https://api.example.com/obj-true" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/obj-true"

  Scenario: Remote capturePerformance object with network_timing false disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON '{"network_timing": false}'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: Remote capturePerformance object without network_timing key disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON '{"web_vitals": true}'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: Missing capturePerformance key in remote config disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with the "capturePerformance" key omitted
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: Null capturePerformance in remote config disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON 'null'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: String network_timing true inside capturePerformance object disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON '{"network_timing": "true"}'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: String network_timing false inside capturePerformance object disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON '{"network_timing": "false"}'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: Numeric network_timing 1 inside capturePerformance object disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON '{"network_timing": 1}'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: Null network_timing inside capturePerformance object disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON '{"network_timing": null}'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: String capturePerformance true disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON '"true"'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: Numeric capturePerformance 1 disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON '1'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: Numeric capturePerformance 0 disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON '0'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: Negative numeric capturePerformance -1 disables network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/before" through the hooked HTTP client and receives status 200
    When a newer remote config loads with "capturePerformance" set to JSON '-1'
    And the app sends a "GET" request to "https://api.example.com/after" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/after"

  Scenario: Feature flags response without capturePerformance does not change the remote value
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When a "/flags" response arrives without a "capturePerformance" key
    And the app sends a "GET" request to "https://api.example.com/after-flags" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/after-flags"

  Scenario: Feature flags response carrying capturePerformance false does not disable network timing
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When a "/flags" response arrives carrying "capturePerformance" set to false
    And the app sends a "GET" request to "https://api.example.com/after-flags-false" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/after-flags-false"

  Scenario: Enabled remote network timing value survives reset
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When "reset()" is called and session recording is active in the new session before any newer remote config arrives
    And the app sends a "GET" request to "https://api.example.com/after-reset" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/after-reset"

  Scenario: Cached enabled remote network timing value survives reset and an app relaunch
    Given the SDK was initialized with token "test-token", local network timing set to true, and remote config "capturePerformance" set to true cached in persistent storage
    When "reset()" is called
    And the app relaunches a new SDK instance against the same persistent storage with local network timing set to true and session recording active before a fresh remote config arrives
    And the app sends a "GET" request to "https://api.example.com/after-reset-relaunch" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/after-reset-relaunch"

  Scenario: Cached capturePerformance true applies immediately at app relaunch
    Given persistent storage holds a cached remote config with session replay enabled and "capturePerformance" set to true
    When the app launches an SDK instance against that persistent storage with token "test-token", local network timing set to true, and session recording active before a fresh remote config arrives
    And the app sends a "GET" request to "https://api.example.com/cached-on" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/cached-on"

  Scenario: Cached capturePerformance false keeps network timing off across an app relaunch
    Given persistent storage holds a cached remote config with session replay enabled and "capturePerformance" set to false
    And the app launches an SDK instance against that persistent storage with token "test-token", local network timing set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/before-fresh-config" through the hooked HTTP client and receives status 200 before a fresh remote config arrives
    And a fresh remote config then arrives with "capturePerformance" set to true
    And the app sends a "GET" request to "https://api.example.com/after-fresh-config" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/before-fresh-config"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/after-fresh-config"

  Scenario: Cached session replay config without cached capturePerformance stays off before remote config arrives
    Given persistent storage holds a cached session replay config with no cached "capturePerformance" value
    And the SDK is initialized against that persistent storage with token "test-token", local network timing set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/before-remote-config" through the hooked HTTP client and receives status 200 before the remote config arrives
    And the remote config then arrives with "capturePerformance" set to true
    And the app sends a "GET" request to "https://api.example.com/after-remote-config" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/before-remote-config"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/after-remote-config"

  Scenario: Fresh launch with no cached remote config records nothing before the first remote config arrives
    Given persistent storage is empty
    And "setup()" runs with token "test-token" and local network timing set to true while the initial remote config request is still pending
    When the app sends a "GET" request to "https://api.example.com/request-a" through the hooked HTTP client and receives status 200 before the first remote config arrives
    And the first remote config arrives with session replay enabled and "capturePerformance" set to true so session recording becomes active
    And the app sends a "GET" request to "https://api.example.com/request-b" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/request-b"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://api.example.com/request-a"

  # Requirement: Request start and duration

  Scenario: Hook reporting complete response body measures duration through body completion, where the SDK offers it
    Given an SDK whose HTTP hook reports when the response body is complete, where the SDK offers it
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/streamed-body" at epoch time 1760000000000 ms
    And the response headers arrive at epoch time 1760000000100 ms and the 512-byte response body finishes at epoch time 1760000000400 ms
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/streamed-body" should have "timestamp" equal to 1760000000000 and "duration" equal to 400

  Scenario: Connection setup duration is included in the recorded request duration
    Given the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/connect-timing" at epoch time 1760000000000 ms
    And the HTTP client spends 80 ms establishing the connection and finishes receiving the status 200 response 120 ms after connection setup
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/connect-timing" should have "timestamp" equal to 1760000000000 and "duration" equal to 200

  Scenario: Client queue wait time is included in duration when the hook runs before the queue, where the SDK offers it
    Given an SDK whose HTTP hook sees the request before the HTTP client's queue, where the SDK offers it
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/queued" at epoch time 1760000000000 ms
    And the request waits 200 ms in the HTTP client's queue and finishes 100 ms after leaving the queue
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/queued" should have "timestamp" equal to 1760000000000 and "duration" equal to 300

  Scenario: Response served from the HTTP client cache uses the current request start and duration, where the SDK offers it
    Given an SDK whose hooked HTTP client can serve responses from a local HTTP cache, where the SDK offers it
    And the HTTP client stored a cached status 200 response for "https://api.example.com/cached" one day earlier at epoch time 1759913600000 ms
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/cached" at epoch time 1760000000000 ms
    And the HTTP client serves the response from its cache 5 ms later at epoch time 1760000000005 ms
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/cached" should have "timestamp" equal to 1760000000000 and "duration" equal to 5
    And the outer "rrweb/network@1" event should have "timestamp" equal to 1760000000000 or 1760000000005

  Scenario: Hook reporting only response headers measures duration until headers arrive, where the SDK offers it
    Given an SDK whose HTTP hook reports only when the response headers arrive, where the SDK offers it
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/headers-only" at epoch time 1760000000000 ms
    And the status 200 response headers arrive at epoch time 1760000000100 ms while the response body finishes at epoch time 1760000000400 ms
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/headers-only" should have "timestamp" equal to 1760000000000 and "duration" equal to 100

  Scenario: Request whose end is not visible omits duration instead of sending zero or null, where the SDK offers it
    Given an SDK whose HTTP hook cannot see the end of a request and records completed requests later, where the SDK offers it
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request whose end is not visible to the hook to "https://api.example.com/no-visible-end" at epoch time 1760000000000 ms and it completes
    And the SDK triggers late network recording and flushes
    Then the recorded request item for "https://api.example.com/no-visible-end" should have "timestamp" equal to 1760000000000
    And the recorded request item should omit the "duration" field and not set it to 0 or null

  Scenario: The wall clock steps back while a request is running
    Given the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app starts a "GET" request to "https://api.example.com/ping" through the hooked HTTP client at wall-clock epoch time 1760000000000 ms
    And 300 ms of real elapsed time passes while the device wall clock steps backward by 350 ms (50 ms before the start time) so the request completes with status 200 at wall-clock epoch time 1759999999950 ms
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/ping" with "responseStatus" equal to 200 and "timestamp" equal to 1760000000000
    And the recorded request item should have "duration" equal to 0 (when derived from the wall clock) or 300 (when derived from a monotonic clock), and never -50 or negative
    And when the outer "rrweb/network@1" event is stamped with the request end, its "timestamp" should be greater than or equal to the recorded request item "timestamp"

  # Requirement: Requests without a response

  Scenario: Connection failure before any response omits responseStatus and transferSize
    Given the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to unreachable "https://unreachable.example.com/items" at epoch time 1760000000000 ms
    And the connection fails 50 ms later and the SDK's hook observes the failure
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://unreachable.example.com/items" with "method" equal to "GET", "timestamp" equal to 1760000000000, and "duration" equal to 50
    And the recorded request item should omit "responseStatus" and not set it to 0, a negative integer, or null
    And the recorded request item should omit "transferSize"

  Scenario: Timed-out request records timeout duration and omits responseStatus
    Given the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://slow.example.com/items" at epoch time 1760000000000 ms
    And the request receives no response and times out 10000 ms after it started, which the SDK's hook observes
    And the SDK flushes
    Then the recorded request item for "https://slow.example.com/items" should have "duration" equal to 10000
    And the recorded request item should omit "responseStatus" and not set it to 0, a negative integer, or null
    And the recorded request item should omit "transferSize"

  Scenario: HTTP 500 error response is recorded with its status code
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request with no body to "https://api.example.com/error" through the hooked HTTP client
    And the server responds with status 500 and a 64-byte error body
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/error" should have "responseStatus" equal to 500 and "transferSize" equal to 64

  Scenario: Connection drop during response body keeps responseStatus and omits transferSize, where the SDK offers it
    Given an SDK whose HTTP hook reports when the response body is complete, where the SDK offers it
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request with a 500-byte body to "https://api.example.com/large" at epoch time 1760000000000 ms
    And the server responds with status 200 and header "Content-Length" set to "1000000", and the connection drops after 10000 bytes at 300 ms after request start
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/large" should have "responseStatus" equal to 200 and "duration" equal to 300
    And the recorded request item should omit "transferSize" and not set it to 1000500, 10500, 500, 0, or null

  Scenario: The app closes or cancels the response body before it is complete, where the SDK offers it
    Given an SDK whose HTTP hook observes the response body, where the SDK offers it
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request with a 500-byte body to "https://api.example.com/large" at epoch time 1760000000000 ms
    And the response headers arrive 100 ms later at epoch time 1760000000100 ms with status 200 and header "Content-Length" set to "1000000"
    And the app reads 10 bytes and closes or cancels the response body before it is complete 250 ms after request start at epoch time 1760000000250 ms
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/large" should have "responseStatus" equal to 200, "timestamp" equal to 1760000000000, and "duration" equal to 250
    And the recorded request item should omit "transferSize" and not set it to 1000500, 1000000, 510, 500, 10, 0, or null

  Scenario: Failure after a followed 302 redirect records original URL and omits responseStatus and transferSize
    Given "https://api.example.com/old" responds with status 302 redirecting to unreachable "https://down.example.com/new"
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/old" through the hooked HTTP client, the client follows the redirect, and the hook observes the connection failure
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item with "name" equal to "https://api.example.com/old"
    And the recorded request item should omit "responseStatus" and not set it to 302, 0, or null
    And the recorded request item should omit "transferSize"

  # Requirement: Transfer size

  Scenario: Response with a known body size and no request body sets transferSize to response bytes
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request with no body to "https://api.example.com/payload" through the hooked HTTP client
    And the server responds with status 200 and a 2048-byte body
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/payload" should have "transferSize" equal to 2048

  Scenario: Request and response with known body sizes set transferSize to their sum
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request with a 100-byte body to "https://api.example.com/payload" through the hooked HTTP client
    And the server responds with status 200 and a 2048-byte body
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/payload" should have "transferSize" equal to 2148

  Scenario: Chunked response of unknown length omits transferSize even when request body size is known
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request with a 100-byte body to "https://api.example.com/chunked" through the hooked HTTP client
    And the server sends a chunked status 200 response for which the HTTP client reports an unknown body length
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/chunked" should omit "transferSize" and not set it to 99, 100, 0, -1, or null

  Scenario: Streaming request body of unknown length omits transferSize even when response body size is known, where the SDK offers it
    Given an SDK whose hooked HTTP client allows sending a request body of unknown length, where the SDK offers it
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request with a body of unknown length to "https://api.example.com/upload-stream" through the hooked HTTP client
    And the server responds with status 200 and a 2048-byte body
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/upload-stream" should omit "transferSize" and not set it to 2047, 2048, 0, -1, or null

  Scenario: Failed request with a known request body omits transferSize
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request with a 100-byte body to unreachable "https://unreachable.example.com/upload" through the hooked HTTP client and the request fails before any response arrives
    And the SDK flushes
    Then the recorded request item for "https://unreachable.example.com/upload" should omit "transferSize" and not set it to 100, 99, 0, or null

  Scenario: Empty 204 response not served from cache omits transferSize instead of sending zero
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "DELETE" request with no body to "https://api.example.com/items/1" through the hooked HTTP client
    And the origin server responds with status 204 and an empty body not served from a cache
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/items/1" should have "responseStatus" equal to 204
    And the recorded request item should omit "transferSize" and not set it to 0 or null

  Scenario: HEAD response announcing Content-Length omits transferSize
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "HEAD" request with no body to "https://api.example.com/archive.tar" through the hooked HTTP client
    And the server responds with status 200, header "Content-Length" set to "2048", and no response body
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/archive.tar" should have "method" equal to "HEAD" and "responseStatus" equal to 200
    And the recorded request item should omit "transferSize" and not set it to 2048, 0, or null

  Scenario: An uncached 304 response with Content-Length omits transferSize
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request with no body to "https://api.example.com/conditional" through the hooked HTTP client
    And the origin server responds with an uncached status 304 response carrying header "Content-Length" set to "2048" and no response body
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/conditional" should have "responseStatus" equal to 304
    And the recorded request item should omit "transferSize" and not set it to 2048, 0, or null

  Scenario: HTTP client cache hit reports transferSize zero, where the SDK offers it
    Given an SDK that sends "transferSize" 0 when the HTTP client serves a response body from its cache, where the SDK offers it
    And the HTTP client holds a fresh cached 2048-byte status 200 response for "https://api.example.com/static-asset"
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request with no body to "https://api.example.com/static-asset" and the HTTP client serves the response body from its cache
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/static-asset" should have "transferSize" equal to 0

  Scenario: Server replacing a revalidated cached copy reports the new response transferSize, where the SDK offers it
    Given an SDK that sends "transferSize" 0 when the HTTP client serves a response body from its cache, where the SDK offers it
    And the HTTP client holds a cached response for "https://api.example.com/revalidated" that must be checked with the origin server
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request with no body to "https://api.example.com/revalidated" and the origin server answers the revalidation check with status 200 and a new 2048-byte body
    And the SDK flushes
    Then the recorded request item for "https://api.example.com/revalidated" should have "transferSize" equal to 2048

  # Requirement: Recorded URL

  Scenario: Non-HTTP scheme data URL is skipped and leaks no payload content, where the SDK offers it
    Given an SDK whose hooked HTTP client can load a "data:" URL, where the SDK offers it
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app loads "data:text/plain;base64,c2VjcmV0" through the hooked HTTP client and it completes
    And the app sends a "GET" request to "https://api.example.com/users" through the same HTTP client and receives status 200
    And the SDK flushes
    Then no delivered "$snapshot" event should contain an "rrweb/network@1" item for "data:text/plain;base64,c2VjcmV0"
    And no delivered "$snapshot" event should contain "c2VjcmV0"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/users"

  Scenario: WebSocket connection is skipped and leaks no query token
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app opens a WebSocket connection to "wss://api.example.com/socket?token=abc123" through the hooked HTTP client and closes the connection
    And the app sends a "GET" request to "https://api.example.com/users" through the same HTTP client and receives status 200
    And the SDK flushes
    Then no delivered "$snapshot" event should contain an "rrweb/network@1" item for the WebSocket connection or with "responseStatus" 101
    And no delivered "$snapshot" event should contain "abc123"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/users"

  Scenario: Query string is preserved in name by default
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/items?page=2" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the recorded request item should have "name" equal to "https://api.example.com/items?page=2"

  Scenario: URL fragment is stripped from name by default
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/items?page=2#access_token=secret" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the recorded request item should have "name" equal to "https://api.example.com/items?page=2"
    And no delivered "$snapshot" event should contain "access_token=secret" or "secret"

  Scenario: App URL rewrite hook redacts sensitive query values before queueing, where the SDK offers it
    Given an SDK that lets the app rewrite or redact the recorded network URL, where the SDK offers it
    And the SDK is initialized with token "test-token", a URL rewrite callback that removes the "token" query parameter, local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/items?page=2&token=abc123" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "rrweb/network@1" item should have "name" equal to "https://api.example.com/items?page=2"
    And no delivered "$snapshot" event should contain "abc123"

  Scenario: User name and password credentials in the URL are stripped from name
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://user:secret@api.example.com/items?page=2" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the recorded request item should have "name" equal to "https://api.example.com/items?page=2"
    And no delivered "$snapshot" event should contain "user:secret" or "secret"

  Scenario: User name without a password in the URL is stripped from name
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://TOKEN@api.example.com/items" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the recorded request item should have "name" equal to "https://api.example.com/items"
    And no delivered "$snapshot" event should contain "TOKEN"

  Scenario: Followed redirect records one item with original URL, final status, and total duration, where the SDK offers it
    Given an SDK whose HTTP hook reports when the response body is complete, where the SDK offers it
    And "https://api.example.com/old" responds after 50 ms with status 302 redirecting to "https://api.example.com/new"
    And "https://api.example.com/new" responds 70 ms later with status 200 and a 256-byte body
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/old" at epoch time 1760000000000 ms and the HTTP client follows the redirect
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item in total
    And that item should have "name" equal to "https://api.example.com/old", "responseStatus" equal to 200, "timestamp" equal to 1760000000000, and "duration" equal to 120

  Scenario: Followed redirect strips credentials from original URL and omits signed redirect target URL
    Given "https://user:secret@api.example.com/a" responds with status 302 redirecting to "https://cdn.example.com/b?sig=abc123"
    And "https://cdn.example.com/b?sig=abc123" responds with status 200 and a 256-byte body
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "GET" request to "https://user:secret@api.example.com/a" through the hooked HTTP client and the client follows the redirect
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item in total
    And that item should have "name" equal to "https://api.example.com/a" and "responseStatus" equal to 200
    And no delivered "$snapshot" event should contain "secret" or "abc123"

  # Requirement: Own ingestion requests

  Scenario: SDK own uploads to batch, e, i, and snapshot endpoints are skipped, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://us.i.posthog.com", snapshot endpoint "/s/", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the SDK sends "POST" ingestion requests through the hooked HTTP client to "https://us.i.posthog.com/batch", "https://us.i.posthog.com/e/", "https://us.i.posthog.com/i/", and "https://us.i.posthog.com/s/"
    And the app sends a "GET" request to "https://api.example.com/items" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/items"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://us.i.posthog.com/batch", "https://us.i.posthog.com/e/", "https://us.i.posthog.com/i/", or "https://us.i.posthog.com/s/"

  Scenario: SDK own uploads under a configured PostHog host path prefix are skipped, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://proxy.example.com/ph", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the SDK sends "POST" ingestion requests through the hooked HTTP client to "https://proxy.example.com/ph/batch" and "https://proxy.example.com/ph/i/"
    And the app sends a "GET" request to "https://api.example.com/items" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/items"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://proxy.example.com/ph/batch" or "https://proxy.example.com/ph/i/"

  Scenario: Own ingestion host comparison ignores uppercase host letters and explicit default port, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://us.i.posthog.com", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the SDK sends a "POST" ingestion request through the hooked HTTP client to "https://US.I.POSTHOG.COM:443/batch"
    And the app sends a "GET" request to "https://api.example.com/items" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/items"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://US.I.POSTHOG.COM:443/batch"

  Scenario: App request using a different scheme than the PostHog host is recorded, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://us.i.posthog.com", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request to "http://us.i.posthog.com/batch" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item with "name" equal to "http://us.i.posthog.com/batch"

  Scenario: Own ingestion path with a query string or without a trailing slash is skipped, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://us.i.posthog.com", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the SDK sends "POST" ingestion requests through the hooked HTTP client to "https://us.i.posthog.com/e/?compression=gzip" and "https://us.i.posthog.com/e"
    And the app sends a "GET" request to "https://api.example.com/items" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/items"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://us.i.posthog.com/e/?compression=gzip" or "https://us.i.posthog.com/e"

  Scenario: Uploading a snapshot event does not trigger another network timing upload, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://us.i.posthog.com", snapshot endpoint "/s/", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends 1 "GET" request to "https://api.example.com/once" through the hooked HTTP client and receives status 200
    And the SDK flushes so the "$snapshot" upload is sent to "https://us.i.posthog.com/s/"
    And the app sends no further requests and shows no UI changes while the SDK clock advances past the replay flush interval and flushes again
    Then the mock PostHog server should receive 1 "rrweb/network@1" item for "https://api.example.com/once"
    And the mock PostHog server should receive no "rrweb/network@1" item for "https://us.i.posthog.com/s/" and no follow-up "$snapshot" upload caused by the first upload

  Scenario: Subpath beneath an ingestion prefix is skipped as an own upload, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://us.i.posthog.com", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the SDK sends a "POST" ingestion request through the hooked HTTP client to "https://us.i.posthog.com/i/v1/analytics/events"
    And the app sends a "GET" request to "https://api.example.com/items" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/items"
    And no delivered "$snapshot" event should contain an "rrweb/network@1" item for "https://us.i.posthog.com/i/v1/analytics/events"

  Scenario: App request to a longer path segment batches on the PostHog host is recorded, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://us.i.posthog.com", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request to "https://us.i.posthog.com/batches" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item with "name" equal to "https://us.i.posthog.com/batches"

  Scenario: App request to another host with an ingestion path is recorded, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://us.i.posthog.com", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request to "https://api.example.com/batch" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item with "name" equal to "https://api.example.com/batch"

  Scenario: App request to another port on the PostHog host name is recorded, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "http://localhost:8000", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request to "http://localhost:3000/batch" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item with "name" equal to "http://localhost:3000/batch"

  Scenario: App request outside the PostHog host path prefix is recorded, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://proxy.example.com/ph", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request to "https://proxy.example.com/batch" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item with "name" equal to "https://proxy.example.com/batch"

  Scenario: App request to a non-ingestion flags path on the PostHog host is recorded, where the SDK offers it
    Given an SDK whose own ingestion uploads go through the hooked HTTP client, where the SDK offers it
    And the SDK is initialized with token "test-token", PostHog host "https://us.i.posthog.com", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request to "https://us.i.posthog.com/flags" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item with "name" equal to "https://us.i.posthog.com/flags"

  # Requirement: Delivery and session

  Scenario: Batched network items in one snapshot event preserve their individual start timestamps, where the SDK offers it
    Given an SDK that batches multiple replay records into a single "$snapshot" event, where the SDK offers it
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app starts a first "GET" request to "https://api.example.com/first" at epoch time 1760000000000 ms and a second "GET" request to "https://api.example.com/second" at epoch time 1760000000050 ms
    And both requests complete with status 200 and are batched into one "$snapshot" event when the SDK flushes
    Then the item for "https://api.example.com/first" should have "timestamp" equal to 1760000000000
    And the item for "https://api.example.com/second" should have "timestamp" equal to 1760000000050

  Scenario: Hybrid SDK with hooks in both managed and native layers records one item per request, where the SDK offers it
    Given a hybrid SDK with an HTTP hook in its managed layer and an HTTP hook in its embedded native SDK, where the SDK offers it
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends 1 "GET" request to "https://api.example.com/dedup" that passes through both hooks and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item in total for "https://api.example.com/dedup"

  Scenario: Natural session rotation attributes an in-flight request to the new session when the SDK attributes at completion, where the SDK offers it
    Given an SDK that attributes network requests to the session active at completion, where the SDK offers it
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active in session "session-a"
    When the app starts an in-flight "GET" request to "https://api.example.com/spanning-rotation" at epoch time 1760000000000 ms
    And session "session-b" replaces "session-a" at epoch time 1760000000050 ms without a call to "reset()", "optOut()", or "close()", and session recording is active in "session-b"
    And the request to "https://api.example.com/spanning-rotation" completes with status 200 at epoch time 1760000000120 ms
    And the SDK flushes
    Then the delivered "$snapshot" events for session "session-b" should contain 1 "rrweb/network@1" item for "https://api.example.com/spanning-rotation" with item "timestamp" equal to 1760000000000
    And no delivered "$snapshot" event for session "session-a" should contain an "rrweb/network@1" item for "https://api.example.com/spanning-rotation"

  Scenario: Natural session rotation never attributes an in-flight request to the new session when the SDK attributes at start, where the SDK offers it
    Given an SDK that attributes network requests to the session active at request start, where the SDK offers it
    And the SDK clock is fixed at epoch time 1760000000000 ms
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active in session "session-a"
    When the app starts an in-flight "GET" request to "https://api.example.com/spanning-rotation" at epoch time 1760000000000 ms
    And session "session-b" replaces "session-a" at epoch time 1760000000050 ms without a call to "reset()", "optOut()", or "close()", and session recording is active in "session-b"
    And the request to "https://api.example.com/spanning-rotation" completes with status 200 at epoch time 1760000000120 ms
    And the app sends a "GET" request to "https://api.example.com/in-session-b" in session "session-b" and receives status 200
    And the SDK flushes
    Then no delivered "$snapshot" event for session "session-b" should contain an "rrweb/network@1" item for "https://api.example.com/spanning-rotation"
    And the delivered "$snapshot" events for session "session-b" should contain 1 "rrweb/network@1" item for "https://api.example.com/in-session-b"

  Scenario: reset while a request is in flight drops that request from both users' recordings
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, user "user-a" identified, and session recording active in session "session-a"
    And the app starts an in-flight "GET" request to "https://api.example.com/user-a-inflight" through the hooked HTTP client
    When "reset()" is called, user "user-b" is identified, and session recording becomes active for "user-b" in session "session-b"
    And the app sends a "GET" request to "https://api.example.com/user-b-request" through the hooked HTTP client and receives status 200
    And the in-flight request to "https://api.example.com/user-a-inflight" then completes with status 200
    And the SDK flushes
    Then no delivered "$snapshot" event in session "session-a" or session "session-b" should contain an "rrweb/network@1" item for "https://api.example.com/user-a-inflight"
    And the delivered "$snapshot" events for "user-b" in session "session-b" should contain 1 "rrweb/network@1" item for "https://api.example.com/user-b-request"

  Scenario: optOut and optIn while a request is in flight drops the pre-optOut request
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app starts an in-flight "GET" request to "https://api.example.com/pre-optout-inflight" through the hooked HTTP client
    When "optOut()" and then "optIn()" are called and session recording becomes active again
    And the app sends a "GET" request to "https://api.example.com/post-optin-request" through the hooked HTTP client and receives status 200
    And the in-flight request to "https://api.example.com/pre-optout-inflight" then completes with status 200
    And the SDK flushes
    Then no delivered "$snapshot" event in any session should contain an "rrweb/network@1" item for "https://api.example.com/pre-optout-inflight"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/post-optin-request" in the active session after "optIn()"

  Scenario: close and setup for another project while a request is in flight drops it from both projects
    Given the SDK is initialized for project A with token "token-project-a", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And the app starts an in-flight "GET" request to "https://api.example.com/project-a-inflight" through the hooked HTTP client
    When "close()" is called and "setup()" is called for project B with token "token-project-b", local network timing set to true, project B remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/project-b-request" through the hooked HTTP client and receives status 200
    And the in-flight request to "https://api.example.com/project-a-inflight" then completes with status 200
    And the SDK flushes
    Then neither project A nor project B should receive a "$snapshot" event containing an "rrweb/network@1" item for "https://api.example.com/project-a-inflight"
    And project B should receive a "$snapshot" event containing 1 "rrweb/network@1" item for "https://api.example.com/project-b-request"

  Scenario: Already-captured snapshot event in the delivery queue is still delivered after reset
    Given the SDK is initialized with token "test-token", no hold on the replay buffer, local network timing set to true, remote config "capturePerformance" set to true, user "user-a" identified, and session recording active in session "session-a"
    And the app completes a "GET" request to "https://api.example.com/captured-before-reset" and the SDK captures its "$snapshot" event into the delivery queue before upload
    When "reset()" is called, user "user-b" is identified, and the SDK flushes
    Then the mock PostHog server should receive the queued "$snapshot" event containing "https://api.example.com/captured-before-reset" in session "session-a"

  Scenario: Already-captured snapshot event in the delivery queue is still delivered after optOut
    Given the SDK is initialized with token "test-token", no hold on the replay buffer, local network timing set to true, remote config "capturePerformance" set to true, and session recording active in session "session-a"
    And the app completes a "GET" request to "https://api.example.com/captured-before-optout" and the SDK captures its "$snapshot" event into the delivery queue before upload
    When "optOut()" is called and the SDK flushes
    Then the mock PostHog server should receive the queued "$snapshot" event containing "https://api.example.com/captured-before-optout" in session "session-a"

  Scenario: Request waiting in an uncaptured replay batch at reset is dropped while already-captured snapshots are delivered, where the SDK offers it
    Given an SDK that batches completed replay records before capturing a "$snapshot" event, where the SDK offers it
    And the SDK is initialized with token "test-token", no hold on the replay buffer, local network timing set to true, remote config "capturePerformance" set to true, user "user-a" identified, and session recording active in session "session-a"
    And a "$snapshot" event containing a first request to "https://api.example.com/captured-first" for "user-a" has already been captured into the delivery queue
    And a second request to "https://api.example.com/waiting-in-batch" for "user-a" has completed and is still waiting in the uncaptured replay batch
    When "reset()" is called before the SDK captures a "$snapshot" event from that waiting batch
    And user "user-b" is identified, session recording is active in session "session-b", and the SDK flushes
    Then no delivered "$snapshot" event in session "session-a" or session "session-b" should contain an "rrweb/network@1" item for "https://api.example.com/waiting-in-batch"
    And the mock PostHog server should receive the already-captured "$snapshot" event for "https://api.example.com/captured-first" in session "session-a"

  Scenario: Request waiting in an uncaptured replay batch at optOut is dropped even after optIn while already-captured snapshots are delivered, where the SDK offers it
    Given an SDK that batches completed replay records before capturing a "$snapshot" event, where the SDK offers it
    And the SDK is initialized with token "test-token", no hold on the replay buffer, local network timing set to true, remote config "capturePerformance" set to true, and session recording active in session "session-a"
    And a "$snapshot" event containing a first request to "https://api.example.com/captured-first" has already been captured into the delivery queue
    And a second request to "https://api.example.com/waiting-in-batch" has completed and is still waiting in the uncaptured replay batch
    When "optOut()" and then "optIn()" are called before the SDK captures a "$snapshot" event from that waiting batch
    And session recording becomes active again and the SDK flushes
    Then no delivered "$snapshot" event in any session should contain an "rrweb/network@1" item for "https://api.example.com/waiting-in-batch"
    And the mock PostHog server should receive the already-captured "$snapshot" event for "https://api.example.com/captured-first" in session "session-a"

  Scenario: Request waiting in an uncaptured replay batch at close is dropped across setup for another project, where the SDK offers it
    Given an SDK that batches completed replay records before capturing a "$snapshot" event, where the SDK offers it
    And the SDK is initialized for project A with token "token-project-a", no hold on the replay buffer, local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And a "$snapshot" event containing a first request to "https://api.example.com/captured-first" for project A has already been captured into the delivery queue
    And a second request to "https://api.example.com/waiting-in-batch" has completed and is still waiting in the uncaptured replay batch
    When "close()" is called before the SDK captures a "$snapshot" event from that waiting batch
    And "setup()" is called for project B with token "token-project-b", local network timing set to true, project B remote config "capturePerformance" set to true, and session recording active
    And the app sends a "GET" request to "https://api.example.com/project-b-after-close" and receives status 200
    And the SDK flushes
    Then neither project A nor project B should receive a "$snapshot" event containing an "rrweb/network@1" item for "https://api.example.com/waiting-in-batch"
    And project A should receive the already-captured "$snapshot" event for "https://api.example.com/captured-first"
    And project B should receive a "$snapshot" event containing 1 "rrweb/network@1" item for "https://api.example.com/project-b-after-close"

  Scenario: A request waits in a batch when stopSessionRecording() is called, where the SDK offers it
    Given an SDK that batches completed replay records before capturing a "$snapshot" event, where the SDK offers it
    And the SDK is initialized with token "test-token", no hold on the replay buffer, local network timing set to true, remote config "capturePerformance" set to true, and session recording active in session "session-a"
    And a "GET" request to "https://api.example.com/waiting-in-batch" completes while session recording is active and its item is placed in the waiting replay batch
    When the app calls "stopSessionRecording()" before the SDK captures a "$snapshot" event from that waiting batch
    And the SDK flushes
    Then the waiting replay batch should be finalized and delivered in the stopped session "session-a"
    And the delivered "$snapshot" events in session "session-a" should contain 1 "rrweb/network@1" item for "https://api.example.com/waiting-in-batch"

  Scenario: Completed request awaiting late recording at reset is dropped from both users, where the SDK offers it
    Given an SDK that can record a completed request late after capture was paused, where the SDK offers it
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, user "user-a" identified, and session recording active in session "session-a"
    And a first request to "https://api.example.com/late-user-a" completes for "user-a" while network timing capture is paused
    When "reset()" is called, user "user-b" is identified, network timing capture resumes, and session recording is active for "user-b" in session "session-b"
    And the app sends a "GET" request to "https://api.example.com/user-b-after-resume" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then no delivered "$snapshot" event in session "session-a" or session "session-b" should contain an "rrweb/network@1" item for "https://api.example.com/late-user-a"
    And the delivered "$snapshot" events for "user-b" in session "session-b" should contain 1 "rrweb/network@1" item for "https://api.example.com/user-b-after-resume"

  Scenario: Completed request awaiting late recording at optOut is dropped even after optIn, where the SDK offers it
    Given an SDK that can record a completed request late after capture was paused, where the SDK offers it
    And the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And a first request to "https://api.example.com/late-pre-optout" completes while network timing capture is paused
    When "optOut()" and then "optIn()" are called, network timing capture resumes, and session recording is active again
    And the app sends a "GET" request to "https://api.example.com/post-optin-after-resume" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then no delivered "$snapshot" event in any session should contain an "rrweb/network@1" item for "https://api.example.com/late-pre-optout"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/post-optin-after-resume"

  Scenario: Completed request awaiting late recording at close is dropped across setup for another project, where the SDK offers it
    Given an SDK that can record a completed request late after capture was paused, where the SDK offers it
    And the SDK is initialized for project A with token "token-project-a", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And a first request to "https://api.example.com/late-project-a" completes while network timing capture is paused
    When "close()" is called and "setup()" is called for project B with token "token-project-b", local network timing set to true, project B remote config "capturePerformance" set to true, network timing capture active, and session recording active
    And the app sends a "GET" request to "https://api.example.com/project-b-after-resume" through the hooked HTTP client and receives status 200
    And the SDK flushes
    Then neither project A nor project B should receive a "$snapshot" event containing an "rrweb/network@1" item for "https://api.example.com/late-project-a"
    And project B should receive a "$snapshot" event containing 1 "rrweb/network@1" item for "https://api.example.com/project-b-after-resume"

  # Requirement: Timing capture fails open

  Scenario: Body size lookup failure preserves the HTTP response and omits transferSize or drops the item
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    When the app sends a "POST" request to "https://api.example.com/upload" whose body size lookup throws after the server answers with status 200 and body "ok"
    And the SDK flushes
    Then the app should receive the status 200 response with body "ok" unchanged
    And "https://api.example.com/upload" should either have 1 "rrweb/network@1" item omitting "transferSize" or have no "rrweb/network@1" item

  Scenario: Internal timing recording failure preserves a successful HTTP response
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And an internal failure occurs while building or queueing the network timing item
    When the app sends a "GET" request to "https://api.example.com/healthy" through the hooked HTTP client and the server answers with status 200 and body "ok"
    And the SDK flushes
    Then the app should receive the status 200 response with body "ok" unchanged
    And no delivered "$snapshot" event should contain a partial or corrupt "rrweb/network@1" item for "https://api.example.com/healthy"

  Scenario: Internal timing recording failure preserves the original HTTP error
    Given the SDK is initialized with token "test-token", local network timing set to true, remote config "capturePerformance" set to true, and session recording active
    And an internal failure occurs while building or queueing the network timing item
    When the app sends a "GET" request to unreachable "https://unreachable.example.com/fail" through the hooked HTTP client and the connection fails with a connection error
    And the SDK flushes
    Then the app should receive the original connection error unchanged
    And no delivered "$snapshot" event should contain a partial or corrupt "rrweb/network@1" item for "https://unreachable.example.com/fail"
