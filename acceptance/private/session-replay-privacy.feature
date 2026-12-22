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

  # Requirement: Mobile replay redacts sensitive headers

  Scenario: Sensitive request and response headers are replaced with redacted before reaching a callback
    Given the SDK is initialized with token "test-token", local network timing enabled, "captureNetworkHeaders" set to true, a "maskCapturedNetworkRequest" callback that records its input and returns it unchanged, remote config "capturePerformance" set to true, remote config "sessionRecording.networkPayloadCapture" set to recordHeaders true, and session recording active
    When the app sends a "GET" request to "https://api.example.com/profile" with headers "Authorization: Bearer secret-123", "X-Gist-Encoded-User-Token: tok-456", and "Content-Type: application/json" through the hooked HTTP client
    And the server responds with status 200 and headers "Set-Cookie: sid=secret-cookie" and "Vary: Accept-Encoding, Origin"
    And the SDK flushes
    Then the callback input "requestHeaders" should have "authorization" equal to "redacted", "x-gist-encoded-user-token" equal to "redacted", and "content-type" equal to "application/json"
    And the delivered "rrweb/network@1" item "responseHeaders" should have "set-cookie" equal to "redacted" and "vary" equal to "Accept-Encoding, Origin"
    And no delivered "$snapshot" event should contain "secret-123", "tok-456", or "secret-cookie"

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
    And the app sends a "GET" request to "https://api.example.com/partial" that receives status 200 in two JSON chunks, and closes the stream after reading only the first chunk
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/raw" should omit "requestBody" and "responseBody"
    And the delivered "rrweb/network@1" item for "https://api.example.com/partial" should omit "responseBody"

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
    And the app sends a "POST" request to "https://api.example.com/ssn" with JSON body "{\"ssn\":\"123456789\"}" and receives status 200 with header "Content-Length" set to "5000000"
    And the app sends a "POST" request to "https://auth.segment.io/v1/batch" with JSON body "{\"event\":\"track\"}" and receives status 200 with JSON body "{\"ok\":true}"
    And the app sends a "POST" request to "https://api.example.com/meta" with JSON body "{\"createdAt\":1760000000008}" and receives status 200 with JSON body "{\"optionId\":\"a2086e30-2564-40d2-b260-074641cd3b89\"}"
    And the SDK flushes
    Then the delivered "rrweb/network@1" item for "https://api.example.com/pay" should have "requestBody" equal to "[SessionRecording] Request body redacted" and "responseBody" equal to "[SessionRecording] Response body redacted as might contain: token"
    And the delivered "rrweb/network@1" item for "https://api.example.com/mc2" should have "requestBody" equal to "[SessionRecording] Request body redacted" and "responseBody" equal to "[SessionRecording] Response body redacted"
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
