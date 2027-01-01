@private @canonical_behavior @acceptance @session_replay_privacy @client
Feature: Session Replay Privacy
  Acceptance tests for the canonical session replay privacy behavior across PostHog SDKs.

  Background:
    Given a fresh SDK acceptance test harness
    And the SDK clock is fixed at "2025-01-01T00:00:00Z"
    And persistent storage is empty
    And the mock PostHog server is reset

  Scenario: Replay privacy masks text in masked elements
    Given the SDK is initialized with token "test-token" and session recording is active
    When a replay snapshot is captured for an element marked as masked containing text "secret"
    Then the replay snapshot should not contain text "secret"
    And the replay snapshot should contain masked text only

  Scenario: Replay privacy excludes no-capture elements
    Given the SDK is initialized with token "test-token" and session recording is active
    When a replay snapshot is captured for an element marked no-capture
    Then the replay snapshot should not include that element or its descendants

  Scenario: Replay privacy redacts sensitive inputs by default
    Given the SDK is initialized with token "test-token" and session recording is active
    When a replay snapshot is captured for a password input containing "secret-password"
    Then the replay snapshot should not contain text "secret-password"

  Scenario: Privacy rules apply before replay data is queued
    Given the SDK is initialized with token "test-token" and session recording is active
    When a replay snapshot containing masked text is processed
    Then queued replay data should already be redacted

  # Requirement: Mobile replay header and body capture is opt-in

  Scenario: Headers and bodies are omitted by default even when remote payload capture is enabled
    Given the SDK is initialized with token "test-token", local network timing enabled, default header and body capture options, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true and recordBody true, and session recording active
    When the app sends a "POST" request to "https://api.example.com/items" with header "Content-Type" set to "application/json" and JSON body "{\"a\":1}" through the hooked HTTP client
    And the server responds with status 200, header "Content-Type" set to "application/json", and JSON body "{\"ok\":true}"
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/items" should omit "requestHeaders", "responseHeaders", "requestBody", and "responseBody"

  Scenario: Remote config disabling body capture drops an in-flight streamed response body while feature flags responses are ignored
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true and recordBody true, and session recording active
    When a feature flags response arrives carrying "sessionRecording.networkPayloadCapture.recordHeaders" set to false
    And the app sends a "GET" request to "https://api.example.com/stream" with header "Accept" set to "application/json" through the hooked HTTP client
    And the server sends status 200 and first response chunk "{\"part\":1,"
    And a remote config update arrives setting "sessionRecording.networkPayloadCapture.recordBody" to false
    And the server sends final response chunk "\"done\":true}" and closes the stream, and the app reads to end-of-stream
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/stream" should include "requestHeaders" with "accept" equal to "application/json"
    And the delivered "rrweb/network@1" item for "https://api.example.com/stream" should omit "responseBody"

  Scenario: Request started before initial replay activation omits headers and bodies if replay activates before completion
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true and recordBody true, and session recording awaiting a linked flag or event trigger with no explicit stop in effect
    When the app sends a "POST" request to "https://api.example.com/pre-activation" with header "Content-Type" set to "application/json" and JSON body "{\"pre\":true}" through the hooked HTTP client
    And the linked flag or event trigger activates session recording before the server sends status 200 with JSON body "{\"ready\":true}" and the app reads to end-of-stream
    And the app sends a "GET" request to "https://api.example.com/after-activation" with header "Accept" set to "application/json" while session recording stays active through status 200 and JSON body "{\"ok\":true}" end-of-stream
    And the SDK flushes
    Then any delivered "rrweb/network@1" item for "https://api.example.com/pre-activation" should omit "requestHeaders", "responseHeaders", "requestBody", and "responseBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/after-activation" should include "requestHeaders" with "accept" equal to "application/json" and "responseBody" equal to "{\"ok\":true}"

  Scenario: Requests with an explicit stop, mid-stream explicit stop, or mid-stream remote disable are dropped even if replay restarts
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true and recordBody true, and session recording active
    When the app calls "stopSessionRecording()", sends a "POST" request to "https://api.example.com/during-stop" with header "Content-Type" set to "application/json" and JSON body "{\"pw\":\"secret\"}" through the hooked HTTP client, and calls "startSessionRecording()" before the server sends status 200 with JSON body "{\"session\":\"tok\"}" and the app reads to end-of-stream
    And the app sends a "GET" request to "https://api.example.com/mid-stop" with header "Accept" set to "application/json" through the hooked HTTP client
    And the server sends status 200 and first response chunk "{\"part\":1," and the app reads the first chunk
    And the app calls "stopSessionRecording()" and then "startSessionRecording()" before the server sends final response chunk "\"secret\":2}" and closes the stream, and the app reads to end-of-stream
    And the app sends a "GET" request to "https://api.example.com/remote-stop" with header "Accept" set to "application/json" through the hooked HTTP client
    And the server sends status 200 and first response chunk "{\"r\":1," and the app reads the first chunk
    And a remote config update sets "sessionRecording" to false and a later remote config update sets "sessionRecording" to an object with "networkPayloadCapture" recordHeaders true and recordBody true before the server sends final response chunk "\"secret\":3}" and closes the stream, and the app reads to end-of-stream
    And the app sends a "GET" request to "https://api.example.com/after-restart" with header "Accept" set to "application/json" while session recording stays active through status 200 and JSON body "{\"ok\":true}" end-of-stream
    And the SDK flushes
    Then no delivered "$snapshot" event should contain "https://api.example.com/during-stop"
    And no delivered "$snapshot" event should contain "https://api.example.com/mid-stop"
    And no delivered "$snapshot" event should contain "https://api.example.com/remote-stop"
    And the delivered "rrweb/network@1" item for "https://api.example.com/after-restart" should include "requestHeaders" with "accept" equal to "application/json" and "responseBody" equal to "{\"ok\":true}"

  Scenario: Wrapper SDK treats unknown mirrored replay state as off and re-checks natively before queueing
    Given a wrapper SDK initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true and recordBody true, and its managed-layer local mirror of replay-active state initially unknown
    When the app sends a "POST" request to "https://api.example.com/startup" with header "Content-Type" set to "application/json" and JSON body "{\"a\":1}" through the hooked HTTP client before the initial native state push arrives (while native replay is already active with no stop before request start or before its record is queued)
    And the initial native state push sets the mirror to active and the app sends a "POST" request to "https://api.example.com/active" with header "Content-Type" set to "application/json" and JSON body "{\"ok\":1}" that completes with status 200 and JSON body "{\"ok\":true}" while native replay stays active
    And the app sends a "POST" request to "https://api.example.com/payload-off" with header "Content-Type" set to "application/json" and JSON body "{\"p\":1}" that completes while the mirror still reports "recordHeaders" true and "recordBody" true
    And native receives a remote config update setting "sessionRecording.networkPayloadCapture" to recordHeaders false and recordBody false before the native SDK receives the record for "https://api.example.com/payload-off" across the bridge
    And after native processes "https://api.example.com/payload-off", remote config "sessionRecording.networkPayloadCapture" is restored to recordHeaders true and recordBody true
    And the app sends a "POST" request to "https://api.example.com/restarted" with header "Content-Type" set to "application/json" and JSON body "{\"c\":3}" that completes while the mirror still reports the prior active generation
    And native session replay stops and restarts before the native SDK receives the record for "https://api.example.com/restarted"
    And the app sends a "POST" request to "https://api.example.com/dropped" with JSON body "{\"b\":2}" that completes while the mirror still reports active
    And native session replay stops before the native SDK receives the record for "https://api.example.com/dropped"
    And the SDK flushes
    Then any delivered "rrweb/network@1" item for "https://api.example.com/startup" should omit "requestHeaders", "responseHeaders", "requestBody", and "responseBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/active" should include "requestHeaders", "requestBody", and "responseBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/payload-off" should omit "requestHeaders", "responseHeaders", "requestBody", and "responseBody"
    And no delivered "$snapshot" event should contain "https://api.example.com/restarted"
    And no delivered "$snapshot" event should contain "https://api.example.com/dropped"

  Scenario: Wrapper SDK drops pre-sync requests when replay stopped before native receipt
    Given a wrapper SDK initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true and recordBody true, and "stopSessionRecording()" called on native before the initial native state push arrives while the managed-layer local mirror is still unknown
    When the app sends a "POST" request to "https://api.example.com/stopped-startup" with header "Content-Type" set to "application/json" and JSON body "{\"s\":1}" through the hooked HTTP client while the mirror is still unknown
    And "startSessionRecording()" runs on native before the native SDK receives the record for "https://api.example.com/stopped-startup" across the bridge
    And after the initial native state push syncs active replay state to the managed mirror, the app sends a "POST" request to "https://api.example.com/post-sync-active" with header "Content-Type" set to "application/json" and JSON body "{\"ok\":2}" that completes with status 200 and JSON body "{\"ok\":true}" while native replay stays active
    And the SDK flushes
    Then no delivered "$snapshot" event should contain "https://api.example.com/stopped-startup"
    And the delivered "rrweb/network@1" item for "https://api.example.com/post-sync-active" should include "requestHeaders", "requestBody", and "responseBody"

  Scenario: Wrapper SDK holds a managed stop against stale pre-stop native pushes and syncs on start
    Given a wrapper SDK initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true and recordBody true, a "maskCapturedNetworkRequest" callback that records every call, and an active mirrored replay state while opted in
    When the app calls "stopSessionRecording()" through the managed API while the native stop bridge call is delayed
    And a stale pre-stop native push reporting active replay state arrives before the native stop completes
    And the app sends a "POST" request to "https://api.example.com/stale-push-after-stop" with header "Content-Type" set to "application/json" and JSON body "{\"s\":2}" that completes with status 200 and JSON body "{\"secret\":\"no\"}" while the native stop is still in flight
    And the SDK flushes
    Then the callback should not be invoked for "https://api.example.com/stale-push-after-stop"
    And no delivered "$snapshot" event should contain "https://api.example.com/stale-push-after-stop"
    When the native stop completes, the app awaits "startSessionRecording()" through the managed API, sends a "POST" request to "https://api.example.com/after-awaited-start" with header "Content-Type" set to "application/json" and JSON body "{\"ok\":3}" that completes with status 200 and JSON body "{\"ok\":true}" immediately after "startSessionRecording()" resolves, and the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/after-awaited-start" should include "requestHeaders", "requestBody", and "responseBody"

  Scenario: Wrapper SDK drops pre-sync requests locally when a masking callback is configured
    Given a wrapper SDK initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true and recordBody true, a "maskCapturedNetworkRequest" callback that records every call and returns null for URLs containing "/login", and its managed-layer local mirror of replay-active state initially unknown while native replay is already active
    When the app sends a "GET" request to "https://api.example.com/login" that completes with status 200 while the mirror is still unknown
    And the SDK flushes
    Then the callback should not be invoked for "https://api.example.com/login"
    And no delivered "$snapshot" event should contain "https://api.example.com/login"
    When the initial native state push sets the mirror to active, the app sends a "GET" request to "https://api.example.com/allowed" that completes with status 200 and JSON body "{\"ok\":true}" while replay stays active, and the SDK flushes
    Then the callback should be invoked for "https://api.example.com/allowed"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/allowed"

  # Requirement: Mobile replay redacts sensitive headers

  Scenario: Sensitive request and response headers are replaced with redacted before reaching a callback
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, a "maskCapturedNetworkRequest" callback that records its input and returns it unchanged, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/profile" with headers "Authorization: Bearer secret-123", "X-Gist-Encoded-User-Token: tok-456", and "Content-Type: application/json" through the hooked HTTP client
    And the server responds with status 200 and headers "Set-Cookie: sid=secret-cookie" and "Vary: Accept-Encoding, Origin"
    And the SDK flushes
    Then the callback input "requestHeaders" should have "authorization" equal to "redacted", "x-gist-encoded-user-token" equal to "redacted", and "content-type" equal to "application/json"
    And the delivered "rrweb/network@1" item "responseHeaders" should have "set-cookie" equal to "redacted" and "vary" equal to "Accept-Encoding, Origin"
    And no delivered "$snapshot" event should contain "secret-123", "tok-456", or "secret-cookie"

  Scenario: Mobile-specific sensitive headers are redacted without redacting non-sensitive Content-Location or X-*-Location variants
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/oauth" with headers "X-Firebase-AppCheck: appcheck-tok", "X-JWT: jwt-tok", "X-JWT-Assertion: jwt-assert", "X-User-Location: home", and "Content-Type: application/json" through the hooked HTTP client
    And the server responds with unfollowed status 302 and headers "Location: myapp://callback?code=abc#access_token=xyz", "Content-Location: /v1/item", and "X-Geo-Location: EU"
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/oauth" should have "requestHeaders.x-firebase-appcheck" equal to "redacted", "requestHeaders.x-jwt" equal to "redacted", "requestHeaders.x-jwt-assertion" equal to "redacted", "requestHeaders.x-user-location" equal to "home", and "requestHeaders.content-type" equal to "application/json"
    And the delivered "rrweb/network@1" item for "https://api.example.com/oauth" should have "responseHeaders.location" equal to "redacted", "responseHeaders.content-location" equal to "/v1/item", and "responseHeaders.x-geo-location" equal to "EU"

  # Requirement: Mobile replay records only bodies it can read without affecting the app

  Scenario: Binary exclusion precedes host deny list and host deny list precedes the body size limit
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app sends a "GET" request with no body to "https://www.google-analytics.com/g/collect" through the hooked HTTP client and receives status 200 with header "Content-Type" set to "image/gif"
    And the app sends a "POST" request with header "Content-Length" set to "5000000" and a JSON body to "https://API.SEGMENT.IO/v1/batch" through the hooked HTTP client and receives status 200 with JSON body "{\"ok\":true}"
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://www.google-analytics.com/g/collect" should omit "requestBody" and "responseBody"
    And the delivered "rrweb/network@1" item for "https://API.SEGMENT.IO/v1/batch" should have "requestBody" equal to "api.segment.io is in deny list" and "responseBody" equal to "api.segment.io is in deny list"

  Scenario: Undecoded compressed and invalid UTF-8 bodies are omitted and early stream close drops partial response body
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app sends a "POST" request to "https://api.example.com/raw" with header "Content-Encoding" set to "gzip" and raw compressed bytes, and receives status 200 with invalid UTF-8 bytes
    And the app sends a "GET" request to "https://api.example.com/partial" that receives status 200 with header "Content-Length" set to "100" in two JSON chunks, and closes the stream after reading only the first 10 bytes
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/raw" should omit "requestBody" and "responseBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/partial" should omit "transferSize" and "responseBody"

  Scenario: Protobuf, gRPC, and non-whitespace ASCII control-character bodies are omitted while normal text with tab, LF, CR, and UTF-8 is kept
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, no "maskCapturedNetworkRequest" callback, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app sends a "POST" request to "https://api.example.com/proto" with header "Content-Type" set to "application/x-protobuf" and body "hello-proto" and receives status 200 with header "Content-Type" set to "application/grpc+proto" and body "hello-proto"
    And the app sends a "POST" request to "https://api.example.com/grpc-web" with header "Content-Type" set to "application/protobuf" and body "hello-proto" and receives status 200 with header "Content-Type" set to "application/grpc-web" and body "hello-proto"
    And the app sends a "POST" request to "https://api.example.com/vnd-proto" with header "Content-Type" set to "application/vnd.google.protobuf" and body "hello-proto" and receives status 200 with header "Content-Type" set to "application/grpc" and body "hello-proto"
    And the app sends a "POST" request to "https://api.example.com/connect-proto" with header "Content-Type" set to "application/proto" and 45-byte body "\n+dGhpc2lzYXJlZnJlc2h0b2tlbnZhbHVlZm9yYWRh-_Q" and receives status 200 with header "Content-Type" set to "application/connect+proto" and 45-byte body "\n+dGhpc2lzYXJlZnJlc2h0b2tlbnZhbHVlZm9yYWRh-_Q"
    And the app sends a "POST" request to "https://api.example.com/legacy-proto" with header "Content-Type" set to "application/x-google-protobuf" and body "hello-proto" and receives status 200 with header "Content-Type" set to "application/x-google-protobuf" and body "hello-proto"
    And the app sends a "POST" request to "https://api.example.com/login-proto" with no "Content-Type" header and valid-UTF-8 protobuf bytes representing fields "ada@example.com" and "hunter2-correct-horse" (hex "0a0f616461406578616d706c652e636f6d121568756e746572322d636f72726563742d686f727365") and receives status 200 with header "Content-Type" set to "application/json" and RFC 8259-valid JSON body "{\r\n\t\"note\": \"café\"\n}"
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/proto" should omit "requestBody" and "responseBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/grpc-web" should omit "requestBody" and "responseBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/vnd-proto" should omit "requestBody" and "responseBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/connect-proto" should omit "requestBody" and "responseBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/legacy-proto" should omit "requestBody" and "responseBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/login-proto" should omit "requestBody" and should have "responseBody" equal to "{\r\n\t\"note\": \"café\"\n}"
    And no delivered "$snapshot" event should contain "hello-proto" or "dGhpc2lzYXJlZnJlc2h0b2tlbnZhbHVlZm9yYWRh-_Q"

  Scenario: Transparently decompressed response waits for end-of-stream rather than compressed Content-Length and forwards transport stream errors unchanged
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, no "maskCapturedNetworkRequest" callback, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/gzip-json" that receives transparently decompressed status 200 with compressed header "Content-Length" set to "67", first decompressed chunk "{\"items\":[\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"]," of 86 bytes, and second decompressed chunk "\"password\":\"secret\"}" followed by end-of-stream, and reads to end-of-stream
    And the app sends a "GET" request to "https://api.example.com/drop" that receives status 200, delivers first chunk "{\"partial\":", and then fails mid-body with a connection-reset stream error while the app reads
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/gzip-json" should have "responseBody" equal to "[SessionRecording] Response body redacted as might contain: password"
    And the app read on "https://api.example.com/drop" should receive the original connection-reset stream error unchanged
    And the delivered "rrweb/network@1" item for "https://api.example.com/drop" should have "responseStatus" equal to 200 and should omit "transferSize" and "responseBody"

  # Requirement: Mobile replay bounds the size of a recorded body

  Scenario: Bodies up to 1000000 bytes are recorded while bodies over 1000000 bytes are replaced with the size marker
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app sends a "POST" request to "https://api.example.com/exact" with a 1000000-byte UTF-8 JSON body and receives status 200 with a 1000001-byte UTF-8 JSON body
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/exact" should have a 1000000-byte "requestBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/exact" should have "responseBody" equal to "[SessionReplay] Body too large to record (> 1000000 bytes)"

  # Requirement: Mobile replay network masking callback

  Scenario: Default body scrubber redacts cards, SSNs, and case-insensitive keywords while preserving timestamps, UUIDs, and markers
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, no "maskCapturedNetworkRequest" callback, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app sends a "POST" request to "https://api.example.com/pay" with JSON body "{\"note\":\"card1 4242 4242 4242 4242 3rd floor\"}" and receives status 200 with JSON body "{\"accessToken\":\"abc\"}"
    And the app sends a "POST" request to "https://api.example.com/mc2" with JSON body "{\"pan\":\"2223003122003222\"}" and receives status 200 with JSON body "{\"pan\":\"2223 0031 2200 3222\"}"
    And the app sends a "POST" request to "https://api.example.com/visa19" with JSON body "{\"pan\":\"4479667352342682672\"}" and receives status 200 with JSON body "{\"pan\":\"4479 6673 5234 2682 672\"}"
    And the app sends a "POST" request to "https://api.example.com/visa19-hyphen" with JSON body "{\"pan\":\"4479-6673-5234-2682-672\"}" and receives status 200 with JSON body "{\"pan\":\"4479667352342682673\"}"
    And the app sends a "POST" request to "https://api.example.com/ssn" with JSON body "{\"ssn\":\"123456789\"}" and receives status 200 with header "Content-Length" set to "5000000"
    And the app sends a "POST" request to "https://auth.segment.io/v1/batch" with JSON body "{\"event\":\"track\"}" and receives status 200 with JSON body "{\"ok\":true}"
    And the app sends a "POST" request to "https://api.example.com/meta" with JSON body "{\"createdAt\":1760000000008}" and receives status 200 with JSON body "{\"optionId\":\"a2086e30-2564-40d2-b260-074641cd3b89\"}"
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/pay" should have "requestBody" equal to "[SessionRecording] Request body redacted" and "responseBody" equal to "[SessionRecording] Response body redacted as might contain: token"
    And the delivered "rrweb/network@1" item for "https://api.example.com/mc2" should have "requestBody" equal to "[SessionRecording] Request body redacted" and "responseBody" equal to "[SessionRecording] Response body redacted"
    And the delivered "rrweb/network@1" item for "https://api.example.com/visa19" should have "requestBody" equal to "[SessionRecording] Request body redacted" and "responseBody" equal to "[SessionRecording] Response body redacted"
    And the delivered "rrweb/network@1" item for "https://api.example.com/visa19-hyphen" should have "requestBody" equal to "[SessionRecording] Request body redacted" and "responseBody" equal to "{\"pan\":\"4479667352342682673\"}"
    And the delivered "rrweb/network@1" item for "https://api.example.com/ssn" should have "requestBody" equal to "[SessionRecording] Request body redacted" and "responseBody" equal to "[SessionReplay] Body too large to record (> 1000000 bytes)"
    And the delivered "rrweb/network@1" item for "https://auth.segment.io/v1/batch" should have "requestBody" equal to "auth.segment.io is in deny list" and "responseBody" equal to "auth.segment.io is in deny list"
    And the delivered "rrweb/network@1" item for "https://api.example.com/meta" should have "requestBody" equal to "{\"createdAt\":1760000000008}" and "responseBody" equal to "{\"optionId\":\"a2086e30-2564-40d2-b260-074641cd3b89\"}"

  Scenario: Custom masking callback replaces the default scrubber and drops records on null or thrown errors
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, a "maskCapturedNetworkRequest" callback that records its input URL, removes "password" from JSON bodies, returns null for "/login", and throws for "/broken", remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app sends a "POST" request to "https://ada:pw123@api.example.com/books#frag-secret" with JSON body "{\"author\":\"Ada\",\"password\":\"secret\"}" and receives status 200
    And the app sends "GET" requests to "https://api.example.com/login" and "https://api.example.com/broken" and receives status 200
    And the SDK flushes
    Then the callback input URL for the "/books" request should equal "https://api.example.com/books"
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item with "name" equal to "https://api.example.com/books" and "requestBody" equal to "{\"author\":\"Ada\"}"
    And no delivered "$snapshot" event should contain "pw123", "frag-secret", "secret", "/login", or "/broken"

  Scenario: Slow masking callback on a multi-threaded native SDK does not delay app response and re-checks gates on return
    Given a multi-threaded native SDK initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, a "maskCapturedNetworkRequest" callback that blocks on a per-request test gate, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/slow-ok" receiving a 1000000-byte UTF-8 JSON response, reads to end-of-stream, and closes the stream while gate 1 is still held
    And the SDK flushes before gate 1 is released
    Then the app read and close calls should complete without waiting for gate 1
    And no "rrweb/network@1" item for "https://api.example.com/slow-ok" should be delivered before gate 1 is released
    When gate 1 is released and the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/slow-ok" with a 1000000-byte "responseBody"
    When the app sends a "GET" request to "https://api.example.com/slow-payload-off" receiving a 200 JSON response body "{\"secret\":\"drop-me\"}" read to end-of-stream whose callback blocks on gate 2 while session replay stays continuously active, a remote config update sets "sessionRecording.networkPayloadCapture.recordBody" to false while gate 2 is held, gate 2 is released, and the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/slow-payload-off" that omits "responseBody"
    When a remote config update re-enables "sessionRecording.networkPayloadCapture.recordBody" to true, the app sends a "GET" request to "https://api.example.com/slow-stopped" whose callback blocks on gate 3, calls "stopSessionRecording()" while gate 3 is held, releases gate 3, and the SDK flushes
    Then no delivered "$snapshot" event should contain "https://api.example.com/slow-stopped"
    When the app calls "startSessionRecording()" to restart session replay, sends a "GET" request to "https://api.example.com/slow-restarted" whose callback blocks on gate 4, calls "stopSessionRecording()" and then "startSessionRecording()" while gate 4 is held, releases gate 4, and the SDK flushes
    Then no delivered "$snapshot" event should contain "https://api.example.com/slow-restarted"
    When the app sends a "GET" request to "https://api.example.com/slow-after-restart" receiving a 200 JSON response body "{\"ok\":true}" read to end-of-stream whose callback blocks on gate 5, gate 5 is released, and the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/slow-after-restart" with "responseBody" equal to "{\"ok\":true}"

  Scenario: Pending post-copy queue drops record-count overflow requests without blocking a multi-threaded native SDK
    Given a multi-threaded native SDK initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, a "maskCapturedNetworkRequest" callback blocked on a test gate, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app completes 33 eligible "GET" requests with small JSON responses while request 1 is blocked inside "maskCapturedNetworkRequest"
    Then all 33 app requests should complete without waiting for the callback
    When the test gate is released and the SDK flushes
    Then at most 32 requests (request 1 plus up to 31 waiting) should be delivered, and the overflow request(s) past the 32-record cap should be dropped

  Scenario: Pending post-copy queue drops byte-cap overflow requests without blocking a multi-threaded native SDK
    Given a multi-threaded native SDK initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, a "maskCapturedNetworkRequest" callback blocked on a test gate, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app completes 17 eligible "GET" requests each with a 1000000-byte UTF-8 JSON response while request 1 is blocked inside "maskCapturedNetworkRequest"
    Then all 17 app requests should complete without waiting for the callback
    When the test gate is released and the SDK flushes
    Then at most 16 requests (request 1 plus up to 15 waiting, totaling at most 16000000 copied body bytes) should be delivered, and the overflow request(s) past the byte cap should be dropped
    And each overflow request should be dropped whole, with no timing-only "rrweb/network@1" item delivered for it

  Scenario: Copied body bytes stay reserved until the replay record is written to disk
    Given a multi-threaded native SDK initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, no "maskCapturedNetworkRequest" callback, the replay queue's disk write blocked on a test gate, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app completes 17 eligible "GET" requests each with a 1000000-byte UTF-8 JSON response and post-copy processing finishes for every admitted record
    Then all 17 app requests should complete without waiting for the replay queue
    And at most 16 records (totaling at most 16000000 copied body bytes) should have been admitted, and the overflow request(s) should be dropped even though post-copy already finished for the admitted ones
    When the test gate is released so the replay queue writes the pending records to disk, the app completes 16 further eligible "GET" requests each with a 1000000-byte UTF-8 JSON response, and the SDK flushes
    Then the 16 further requests should be admitted and delivered, because the written records released their reserved bytes

  Scenario: Records with no copied body use the separate timing-only cap
    Given a multi-threaded native SDK initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, "captureNetworkBodies" set to false, a "maskCapturedNetworkRequest" callback blocked on a test gate, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true, and session recording active
    When the app completes 33 eligible "GET" requests with no recorded body while request 1 is blocked inside "maskCapturedNetworkRequest"
    Then all 33 app requests should complete without waiting for the callback
    When the test gate is released and the SDK flushes
    Then all 33 requests should be delivered, because a record with no copied body counts against the 1024-record timing-only cap rather than the 32-record cap

  Scenario: Single-threaded runtime defers masking to a later event-loop task after read and close return
    Given a single-threaded JavaScript or Dart SDK initialized with token "test-token", local network timing enabled, "captureNetworkBodies" set to true, a "maskCapturedNetworkRequest" callback that appends "callback" to an event log, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordBody true, and session recording active
    When the app reads a 200 JSON response from "https://api.example.com/deferred" to end-of-stream (appending "read-eof"), closes it (appending "close"), and appends "await-resume" on the microtask turn immediately following response delivery
    Then "read-eof", "close", and "await-resume" should all appear in the event log before "callback"
    When the deferred event-loop task completes and the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/deferred"

  # Requirement: React Native captures network headers and bodies in JavaScript

  Scenario: React Native statically disables native network recording at setup when local options or callback are set
    Given a React Native SDK instance initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, "captureNetworkBodies" set to false, a "maskCapturedNetworkRequest" callback returning null for "/login", remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" initially set to recordHeaders false, and session recording active
    When the app sends JavaScript "fetch" requests to "https://api.example.com/login" and "https://api.example.com/before" and receives status 200
    And a remote config update arrives setting "sessionRecording.networkPayloadCapture.recordHeaders" to true
    And the app sends a JavaScript "fetch" request to "https://api.example.com/after" with header "Content-Type" set to "application/json" and receives status 200
    And the SDK flushes
    Then the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/before" with no header or body fields
    And the delivered "$snapshot" events should contain 1 "rrweb/network@1" item for "https://api.example.com/after" with "requestHeaders.content-type" equal to "application/json"
    And no delivered "$snapshot" event should contain "/login"

  # Requirement: Mobile replay network records use the browser field names

  Scenario: Recorded headers and bodies use lower-case header keys and camelCase rrweb network fields
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, "captureNetworkBodies" set to true, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true and recordBody true, and session recording active
    When the app sends a "POST" request to "https://api.example.com/echo" with header "Content-Type" set to "application/json" and JSON body "{\"a\":1}" through the hooked HTTP client
    And the server responds with status 200, header "Content-Type" set to "application/json", and JSON body "{\"ok\":true}"
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/echo" should have "requestHeaders.content-type" equal to "application/json", "responseHeaders.content-type" equal to "application/json", "requestBody" equal to "{\"a\":1}", and "responseBody" equal to "{\"ok\":true}"
