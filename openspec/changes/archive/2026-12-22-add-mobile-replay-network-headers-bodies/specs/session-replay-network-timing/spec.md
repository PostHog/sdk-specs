## MODIFIED Requirements

### Requirement: Network timing wire format

A mobile SDK that captures network timing SHALL send each request as an rrweb plugin event inside a
`$snapshot` event with `$snapshot_source: "mobile"`. The rrweb event SHALL have `type: 6`,
`data.plugin: "rrweb/network@1"` and `data.payload.requests`, an array of request items.

Each request item SHALL use these fields:

| Field | Type | Value |
| --- | --- | --- |
| `name` | string | The request URL (see "Recorded URL") |
| `method` | string | The HTTP method |
| `responseStatus` | integer | The HTTP status code. Omitted when there is no response (see "Requests without a response") |
| `timestamp` | integer | Request start, in epoch milliseconds (see "Request start and duration") |
| `duration` | integer | Non-negative milliseconds (`>= 0`) from request start to request end. Omitted when the SDK cannot see the end (see "Request start and duration") |
| `initiatorType` | string | Always `"fetch"` |
| `entryType` | string | Always `"resource"` |
| `transferSize` | integer | Size in bytes (see "Transfer size") |

A field with no value SHALL be omitted, not sent as `null`.

The rrweb event's own `timestamp` MAY be the request start or the request end. When the session changed
while the request ran, an SDK that records the request in the session at completion SHOULD use the end, so
that the event is not earlier than its session (see "Delivery and session"). The item's `timestamp` is
always the request start.

This capability covers timing only. By itself it SHALL NOT add request or response headers or bodies to
the item. When mobile header or body capture is enabled, or a network capture masking callback is set,
`session-replay-privacy` ("Mobile replay header and body capture is opt-in", "Mobile replay network
records use the browser field names" and "Mobile replay network masking callback") can add
`requestHeaders`, `responseHeaders`, `requestBody` and `responseBody` to an item that this capability
records, rewrite the item, or drop it.

Reference: posthog-android `origin/main` `0175fcc83`
(`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:209-238` builds the item, the payload
and the plugin event, stamped with `maxOf(start, end)` at `:211-212`, `:238`;
`posthog-android/src/main/java/com/posthog/android/replay/PostHogReplayIntegration.kt:1225-1234`
builds the `$snapshot` event; `PostHogOkHttpInterceptor.kt:245-255` captures the `$snapshot` event
directly through `lifecycleToken.instance.capture(...)` when the replay handler does not take the
record). posthog-ios `origin/main` `bbdafdaad`
(`PostHog/Replay/NetworkSample.swift:28-46` builds the item and omits empty fields;
`PostHog/Replay/Plugins/Network/PostHogSessionReplayNetworkPlugin.swift:197-207` builds the payload
and the event, stamped with the request start;
`PostHog/Replay/PostHogReplayIntegration.swift:1123-1131` builds the `$snapshot` event).
posthog-flutter `origin/main` `43b46e886`
(`posthog_flutter/darwin/posthog_flutter/Sources/posthog_flutter/PosthogFlutterPlugin.swift:1376-1400`
builds the item, the payload and the `$snapshot` event, stamped with the request start;
`posthog_flutter/android/src/main/kotlin/com/posthog/flutter/SnapshotSender.kt:90-140` shifts the Dart
wall-clock start onto the replay clock and stamps the plugin event with the request end). posthog-js
is not the reference for this shape: it records the browser's `PerformanceResourceTiming` entry, with
the status in `status` (`packages/browser-common/src/replay/network-plugin.ts:495-553` at
`origin/main` `a2666eb79`).

Covering test: posthog-ios `PostHogTests/NetworkSampleTest.swift:29-52` (all fields) and `:74-91`
(empty fields omitted); `PostHogTests/PostHogReplayCaptureTouchesTest.swift:719-735` (plugin name,
through a manual wrapper). posthog-android
`posthog/src/test/java/com/posthog/PostHogOkHttpInterceptorTest.kt:225-253` (plugin name and replay
handler batching), `:354-366` (`timestamp` and `duration`), `:473-515` (`transferSize`), `:615-624`
(`name`), `:1054-1070` (event timestamp stamped with request end) and
`posthog-android/src/test/java/com/posthog/android/replay/PostHogReplayIntegrationTest.kt:1369`
(`$snapshot_source`). posthog-flutter
`example/ios/RunnerTests/RunnerTests.swift:203-255` and
`posthog_flutter/android/src/test/kotlin/com/posthog/flutter/SnapshotSenderTest.kt:31-70` (item fields,
omitted status and size, and on Android the shifted start and the end event timestamp). posthog-ios does
not assert the event timestamp in unit tests.

#### Scenario: A completed request is recorded
- **GIVEN** network timing capture is on and session replay is active
- **WHEN** the app sends a `GET` request to `https://api.example.com/items?page=2` at epoch time `1760000000000` ms
- **AND** the server answers with status 200 and a 512-byte body, and the request ends 120 ms after it started
- **THEN** the SDK captures a `$snapshot` event with `$snapshot_source` equal to `"mobile"`
- **AND** its snapshot data holds an rrweb event with `type: 6` and `data.plugin: "rrweb/network@1"`
- **AND** `data.payload.requests` holds one item with `name: "https://api.example.com/items?page=2"`, `method: "GET"`, `responseStatus: 200`, `timestamp: 1760000000000`, `duration: 120`, `initiatorType: "fetch"`, `entryType: "resource"` and `transferSize: 512`

#### Scenario: The event timestamp can be the start or the end
- **GIVEN** a request that starts at `T` and ends at `T + 120` ms
- **WHEN** the SDK records it
- **THEN** the rrweb event's `timestamp` is either `T` or `T + 120`
- **AND** the request item's `timestamp` is `T`

#### Scenario: Headers and bodies are not recorded
- **GIVEN** network timing capture is on and header and body capture are off (see `session-replay-privacy`, "Mobile replay header and body capture is opt-in")
- **WHEN** the app sends a request with an `Authorization` header and a JSON body
- **THEN** the SDK records one item with the request's `name` and `method`
- **AND** the item holds no `requestHeaders`, `responseHeaders`, `requestBody` or `responseBody`
