# Session Replay Network Timing Specification

## Purpose

`session-replay-network-timing` is the client-side capture of network request timing in mobile session
replay. For each request that the app sends through a hooked HTTP client, the SDK records the URL, the
method, the status, the start time, the duration and the size. The replay player shows them with the
recording.

It exists because the same project setting must give the same result on each mobile platform. This spec
defines the wire format, when a request is recorded, and what each field means. It covers timing only, not
headers or bodies. `session-replay-privacy` owns the rules for browser URLs and for headers, bodies and
network masking callbacks.

## Applicability

`client` — mobile SDKs that own session replay capture and hook into an HTTP client. Hybrid SDKs
(`posthog-react-native`, `posthog-flutter`, `posthog-kmp`) are in scope where they record requests, through the
embedded native SDK or through a hook in their managed layer. An SDK with both records each request once. An
SDK that does not record network requests is not required to add this capability.

On mobile at `origin/main` `1099925`, `posthog-kmp`'s `captureNetworkTelemetry` option applies on iOS only
(forwarded to `posthog-ios`, `posthog-kmp/src/iosMain/kotlin/com/posthog/kmp/PlatformCapture.ios.kt:17`,
pinned to `posthog-ios` `4.2.0` in `gradle/libs.versions.toml:14`). On Android, `posthog-kmp` ignores the
option and does not capture network timing:
`posthog-kmp/src/androidMain/kotlin/com/posthog/kmp/PostHog.android.kt:24` creates an `internal`
`PostHogAndroid.with(...)` instance (`posthog-kmp/src/jvmCommonMain/kotlin/com/posthog/kmp/PostHog.jvmCommon.kt:9`)
with `implementation` dependencies (`posthog-kmp/build.gradle.kts:123,130`) and exposes no accessor or
interceptor factory, so an app-installed `PostHogOkHttpInterceptor()` targets the uninitialized global
`PostHog` singleton. Browser JS and Wasm targets of `posthog-kmp` are out of scope.

An API that the app calls by hand, with values that the app measured, is out of scope, because the SDK
does not see the request. posthog-unity has only such an API (`RecordNetworkRequest`,
`com.posthog.unity/Runtime/PostHogSDK.cs:1103` at `origin/main` `c6b7a6ab6`), so this spec sets no rule
for it. posthog-flutter also exposes `Posthog().captureNetworkRequest`
(`posthog_flutter/lib/src/posthog.dart:1429-1436` at `origin/main` `43b46e886`) for apps and adapters to
pass measured values: direct app calls with app-measured times and sizes are out of scope for how those
values are measured (though the method itself checks the gates and removes `user:password@`), whereas
Flutter's own HTTP hooks (`posthog_dio` and `posthog_http`) are in scope. The posthog-ios manual wrappers
are in scope, because the SDK sends and measures the request itself.

Browser SDKs are out of scope. posthog-js records the browser's `PerformanceResourceTiming` entries,
which have another shape. Server SDKs are out of scope.

## Public signature(s)

One local option, on by default. Its place depends on the platform:

```swift
// posthog-ios: on the replay config
config.sessionReplayConfig.captureNetworkTelemetry = true
```

```kotlin
// posthog-android: on the interceptor that the app adds to its own OkHttpClient
OkHttpClient.Builder()
    .addInterceptor(PostHogOkHttpInterceptor(captureNetworkTelemetry = true))
    .build()
```

```ts
// posthog-react-native: on the replay config, Android and iOS
// (Android requires @posthog/react-native-plugin 3.2.0+, auto-hooks NetworkingModule,
// and exposes PosthogReactNativePlugin.networkInterceptor() for expo/fetch and custom OkHttp clients)
sessionReplayConfig: { captureNetworkTelemetry: true }
```

```dart
// posthog-flutter: on the replay config, plus a hook from posthog_dio or posthog_http
config.sessionReplayConfig.captureNetworkTelemetry = true;
dio.addPostHog(); // or PostHogHttpClient(), or PostHogHttpOverrides.install()
```

```kotlin
// posthog-kmp: on the replay config, iOS only on mobile (forwarded to posthog-ios)
sessionReplay { captureNetworkTelemetry = true }
```

The remote value is `capturePerformance` in the remote config, a boolean or an object with
`network_timing`.

## Behavior

1. **Observe the request.** Hook into the HTTP client, automatically or through a hook that the app installs.
   Skip a request whose URL is not `http` or `https`, and skip a WebSocket connection.
2. **Check the gates for each request.** The local option, the remote value and active session replay must all
   be on. Check at least when the request completes. Skip a request that started while the user was opted out
   or while session replay was explicitly stopped, that was still running when session replay was explicitly
   stopped, or that completed before the stop without yet being placed in a replay batch. When the SDK
   cannot see that a request completed, and records it later, skip it if a gate closed since its start.
3. **Read the remote value strictly.** `true`, or an object with `network_timing: true`, is on.
   Anything else is off, and so is the time before any remote config is loaded.
4. **Skip the SDK's own uploads.** When the SDK's own requests go through the hook, filter them by host
   and path.
5. **Measure.** Take the start of the app's request, before the connection setup. Take the end at the
   complete response, at an early close or cancel of the response body, or at the headers when the hook
   cannot see the body. Omit the duration when the end is not visible. Duration is never negative.
6. **Build the item.** Use the original URL without its user name, password and fragment, the final status
   and the size. Omit each field that has no value. A request that gets no final response has no status and
   no size. A request whose response body fails, closes or cancels before it is complete keeps its status
   and has no size.
7. **Send it.** Drop a request that started before a call to `reset()`, `optOut()` or `close()` and that is
   not recorded yet. Put every item that is left in an `rrweb/network@1` plugin event in a mobile
   `$snapshot`, alone or with other replay records, in the session of the request.

## State & lifecycle

### State read

- the local network timing option
- `capturePerformance` from the loaded remote config, which can come from the disk cache
- whether session replay is active
- whether the user is opted out when a request starts, or when the SDK resolves the opt-out state, for a
  request that started before that
- whether session replay was explicitly stopped when a request started or while it was running
- whether a gate closed after a request started, in an SDK that cannot see when a request completed
- whether `reset()`, `optOut()` or `close()` was called after a request started
- the current session id
- the configured PostHog host and snapshot endpoint, for the filter of own uploads

### State written

- what the SDK must remember about each request that is running, such as its start time, its URL, and the
  opt-out and explicit-stop state that apply to it, in memory only
- `$snapshot` events, in the replay queue

This capability keeps nothing on disk for itself. `remote-config` owns the cached config.

### Lifecycle behavior

- On a first launch, nothing is recorded until a remote config turns the value on. On later launches the
  cached config applies at once.
- A newer remote config can turn capture on or off while replay records. `reset()` does not change the
  remote value.
- When session replay stops, capture stops with it.
- A request that starts while session replay is explicitly stopped, is still running when
  `stopSessionRecording()` runs, or completed before `stopSessionRecording()` without yet being placed in a
  replay batch is not recorded, even if `startSessionRecording()` runs before completion or late recording.
  Completed requests already placed in a replay batch before `stopSessionRecording()` keep
  `stop-session-recording`'s pending-data finalization.
- A request that starts while the user is opted out is not recorded, also not when the user opts in before
  it completes.
- A request that started before a call to `reset()`, `optOut()` or `close()`, and that is not recorded yet,
  is never recorded.
- When the session changes on its own while a request runs, "Delivery and session" decides where the item
  goes.

## Error handling

- A request that fails before its final response arrives is recorded without `responseStatus` and
  `transferSize`. A redirect that the client followed is not the final response.
- A request that the hook sees fail, close or cancel after the headers of the final response arrived, before
  the response body is complete, keeps its `responseStatus` and has no `transferSize`.
- A response with an error status is recorded with that status.
- A malformed `capturePerformance` value is off.
- An unknown size of either body, or an unknown end, leaves its field out. No stand-in value is sent.
- A failure in timing capture itself leaves the app's HTTP outcome unchanged. When reading a body size
  fails, the SDK omits `transferSize` or drops the item. When recording fails, the SDK drops the item and
  returns the response or rethrows the request's own error.

## Concurrency & ordering guarantees

- Requests can overlap and can complete in any order, so items can arrive out of order. The item's
  `timestamp` gives the start order.
- The gates use the values that are current when they are checked, so two requests that overlap can have
  different results.
- `reset()`, `optOut()` and `close()` can be called while requests are running, or before the SDK records a
  completed request. The SDK drops all of those requests, in whatever order they complete.
- `stopSessionRecording()` can be called while requests are running or before a completed request is placed
  in a replay batch. The SDK drops requests that started while replay was explicitly stopped, were still
  running when `stopSessionRecording()` ran, or completed before it without yet being placed in a replay
  batch; completed requests already placed in a replay batch before `stopSessionRecording()` keep
  `stop-session-recording`'s pending-data finalization.

## Interactions

- **remote-config** — fetches and caches `capturePerformance`. This spec owns how mobile replay reads it.
  Only the remote config endpoint sets the value, not a feature flags response.
- **is-session-replay-active** — is the third gate.
- **stop-session-recording** — stops replay capture explicitly. A request that starts while replay is
  explicitly stopped, is still running when `stopSessionRecording()` runs, or completed before
  `stopSessionRecording()` but has not yet been placed in a replay batch stays out of the recording even if
  `startSessionRecording()` runs before completion or late recording (see "Capture gates"). Completed
  requests already placed in a replay batch before `stopSessionRecording()` keep `stop-session-recording`'s
  pending-data finalization, unlike `reset()`, `optOut()` and `close()` (see "Delivery and session").
- **session-replay-ingestion-controls / session-replay-trigger-groups** — decide whether replay is
  active. They have no separate rule for network timing.
- **session-replay-privacy** — owns the rules for browser URLs and for headers, bodies and network masking
  callbacks. This spec owns the recorded URL of a mobile network item (see "Recorded URL").
- **session-manager** — supplies the session id, and can change it while a request runs.
- **opt-in** — can start replay while a request runs. A request that started while the user was opted out,
  or that was not recorded yet at `optOut()`, stays out of the recording, and already-captured queued
  `$snapshot` events are discarded on `optOut()` (see "Capture gates", "Delivery and session", and `opt-in`).
- **reset** — keeps the remote value, because it is project-scoped config. The requests that are not
  recorded yet are dropped (see "Delivery and session").
- **shutdown** — `close()` drops the requests that are not recorded yet too, because the next `setup()` can
  use another project (see "Delivery and session").
- **tracing-headers** — can use the same HTTP hook, but it is a separate capability with its own option.

## Requirements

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

### Requirement: Capture gates

The SDK SHALL record a request only when all of these are true:

1. The local network timing option (for example `captureNetworkTelemetry`) is on. It SHALL default to
   on.
2. The remote network timing value is on (see "Remote network timing value").
3. Session replay is active, as `is-session-replay-active` reports it.

The gates combine with AND, so the more restrictive side wins: the app can turn capture off when the
project has it on, and the project can turn it off when the app has it on. Neither side can turn it
on alone. This differs from posthog-js, where an explicit client value wins over the remote value.

Sampling, linked flags, trigger groups and other recording controls have no separate rule here. They
reach this capability through gate 3 (see `session-replay-ingestion-controls` and
`session-replay-trigger-groups`).

The SDK SHALL check the gates for each request, with the values current at that time. It SHALL NOT
decide once at setup. The check SHALL happen at least when the request completes. The SDK MAY also
check when the request starts, and then skip a request for which a gate was closed at the start.

An SDK that cannot see when a request completed, and records it later, cannot check the gates at completion.
It SHALL drop such a request when a gate was closed at any time between the start of the request and the
moment it records the item. A pause of the capture in the background is not a closed gate.

The SDK SHALL NOT record a request that started while the user was opted out, also when the user opts in
before the request completes (see `opt-in`). The check at completion does not show this, so the SDK needs
to know the opt-out state at the start of each request.

An SDK does not know the opt-out state before `setup()`. It can also need longer than `setup()` to read the
stored value, for example on Android before the first unlock of the device. If the user is opted out when the
SDK has resolved the state, the SDK SHALL treat each request that started before that moment as started while
the user was opted out. The SDK resolves the state from the stored value, or from the configured start state
when no value is stored or when a wrapper keeps the value itself. If the user is not opted out then, the SDK
MAY record such a request, as posthog-js does (see the next paragraph). A request that started before an
earlier `close()` stays out of the recording in both cases (see "Delivery and session").

A request that starts while session replay is explicitly stopped by `stopSessionRecording()` (or its
platform alias, such as `stopSessionReplay()` on Android), is still running when `stopSessionRecording()`
runs, or completed before `stopSessionRecording()` but has not yet been placed in a replay batch SHALL NOT
be recorded, even if the application calls `startSessionRecording()` before completion or late recording
(see `stop-session-recording`). Completed requests already placed in a replay batch before
`stopSessionRecording()` keep `stop-session-recording`'s pending-data finalization (see "Delivery and
session").

Reference for the late read: posthog-android `origin/main` `0175fcc83`
(`posthog/src/main/java/com/posthog/PostHog.kt:2007-2031`) waits for its storage before it resolves the stored
value.

This opt-out and explicit-stop rule is decided for this spec, not taken from posthog-js. posthog-js
records requests that completed before replay started, as initial entries
(`packages/browser-common/src/replay/network-plugin.ts:98-109` and
`packages/browser-common/src/replay/network-config.ts:377` at `origin/main` `a2666eb79`). Browser SDKs are
out of scope, so this difference needs no fix.

An SDK MAY also pause capture while the app is in the background. A request that completes while capture
is paused MAY be recorded later without `duration`, or not at all.

The option can live on the replay config or on the network hook that the app installs.

Reference: posthog-ios `origin/main` `bbdafdaad`
(`PostHog/Replay/Plugins/Network/PostHogSessionReplayNetworkPlugin.swift:182-185` is the gate;
`PostHog/Replay/Plugins/Network/URLSessionInterceptor.swift:39-42` checks it at the start, `:78-80` at
completion, and `:140-143` when it records the stored sample;
`PostHog/Replay/PostHogReplayIntegration.swift:2574-2610` starts or stops the plugin on each remote config
load; the default is at `PostHog/Replay/PostHogSessionReplayConfig.swift:66-70`). Its hook is not
installed while the user is opted out (`PostHog/PostHogSDK.swift:397-401`, `:3907`), and a stop removes the
stored samples (`PostHogSessionReplayNetworkPlugin.swift:51-61`, `URLSessionInterceptor.swift:164-168`).
posthog-android `origin/main` `0175fcc83`
(`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:31-36` defaults `captureNetworkTelemetry`
to `true`; `:47-52` captures the lifecycle token and checks `shouldRecord` before sending; `:66-68` checks
`canRecordSafely` after the headers arrive and skips wrapping when closed; `:124-130` checks the lifecycle
token, local option, opt-out, remote value and `isSessionReplayActive()`; `:145-163` checks the lifecycle
token, local option, opt-out, WebSocket upgrade and own ingestion; `:184-186`, `:206-208` and `:240-242`
recheck before recording and sending). Both SDKs resolve the opt-out state from the stored value or the
configuration (`PostHog/PostHogSDK.swift:330-337`,
`posthog/src/main/java/com/posthog/PostHog.kt:2007-2031`). posthog-flutter `origin/main` `43b46e886`
(`posthog_flutter/lib/src/posthog_config.dart:761` defaults `captureNetworkTelemetry` to `true` and
checks it on the Dart side at `posthog_flutter/lib/src/posthog_flutter_io.dart:1351-1353`;
`posthog_flutter/darwin/posthog_flutter/Sources/posthog_flutter/PosthogFlutterPlugin.swift:170-173,1373`
checks `isSessionReplayNetworkTimingEnabledRemotely()`, added in posthog-ios `4aba3ff32b`, and
`isSessionReplayActive()`;
`posthog_flutter/android/src/main/kotlin/com/posthog/flutter/PosthogFlutterPlugin.kt:568-572,596` checks
the Android remote getter and `isSessionReplayActive()`, once at completion). The posthog-js rule is at
`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:765-788`
(`origin/main` `a2666eb79`).

Covering test: posthog-ios `PostHogTests/PostHogSessionReplayManualModeTest.swift:398-410` and
`:451-498` (plugins start and stop with recording and with a remote config reload, through a test
plugin). posthog-android `posthog/src/test/java/com/posthog/PostHogOkHttpInterceptorTest.kt:287-351`
(not recorded when no remote config is loaded or before setup), `:770-805` (started while opted out then
`optIn()`, and started opted in then `optOut()`), `:808-827` (local option off, replay inactive at
completion), `:1242-1288` (replay stopped or remote timing disabled before the body finishes),
`:1291-1310` (not wrapped when local option is off), `:2340-2403` (headers arrive while replay is stopped
or remote timing is off, not wrapped or recorded after resuming or enabling) and `:2501-2529` (opted out
between start and headers). posthog-flutter
`posthog_flutter/test/capture_network_request_test.dart:127-141` (local option off),
`example/ios/RunnerTests/RunnerTests.swift:192-201,257-261` and
`posthog_flutter/android/src/test/kotlin/com/posthog/flutter/PosthogFlutterPluginTest.kt:106-118,179-190`
(native gate closed or before setup). posthog-ios and posthog-flutter have no test asserting that a
request is not recorded when it started while the user was opted out, and no SDK tests a restart before the
headers arrive, or a stop followed by a restart while the response body is read.

Exception, posthog-ios manual wrappers: the `URLSession` helpers that the app calls by name
(`postHogData`, `postHogUpload`, `postHogDownload`) check only gate 3. All of them go through one function
(`PostHog/Replay/Plugins/Network/URLSessionExtension.swift:21-50`) and share one guard (`:247-251`). This
exception is accepted as it is. It covers only these helpers, and only gates 1 and 2. The opt-out and
explicit-stop rules above still apply to them.

Known divergence, posthog-android `origin/main` `0175fcc83`: `PostHogOkHttpInterceptor` does not check
whether session replay is explicitly stopped when a request starts (`PostHogOkHttpInterceptor.kt:145-163`),
and `PostHog.stopSessionReplay()` (`PostHog.kt:3534-3549`) does not increment `networkLifecycleGeneration`.
So all three orderings are recorded: a request that starts while replay is explicitly stopped and whose
headers arrive after `startSessionReplay()`; a request that starts while active with both
`stopSessionReplay()` and `startSessionReplay()` before its headers arrive; and a request whose headers
arrive while active and whose body finishes across `stopSessionReplay()` and `startSessionReplay()`. When
headers arrive while replay is stopped, `canRecordSafely` (`:66-68`) skips wrapping and nothing is recorded
(covered by `PostHogOkHttpInterceptorTest.kt:2340-2360`). The opt-out-at-start gap from `08300a34e` was
fixed in `android-v4.4.2` (`#1089`, `#1090`).

Known divergence, posthog-flutter `origin/main` `43b46e886`: none of its three hooks
(`posthog_dio/lib/src/posthog_dio_adapter.dart:48-76`,
`posthog_http/lib/src/posthog_http_client.dart:22-33`,
`posthog_http/lib/src/posthog_http_overrides.dart:85-106,330-346`) reads the opt-out state or explicit-stop
state when a request starts, or tracks `stopSessionRecording()` while a request runs, and the native gate
runs only after the request ends. So a request that starts while the user is opted out (or before `setup()`
when the user is opted out at `setup()`) is recorded when `optIn()` starts replay before the request
completes, and a request that started while replay was explicitly stopped or ran across
`stopSessionRecording()` is recorded when `startSessionRecording()` runs before completion.

Known divergence, posthog-ios `origin/main` `bbdafdaad`: the manual wrappers do not read the opt-out
state or track `stopSessionRecording()`. They read the session id at the start
(`URLSessionExtension.swift:28`), and check only `sessionId` and `isSessionReplayActive()` at completion
(`:247-251`). That is enough when `optIn()` starts a new session, which it does only when the app wanted
replay at the opt-out (`PostHogSDK.swift:3840-3842`). When the app did not, and calls
`startSessionRecording()` after the opt-in, the session stays the same (`:4078-4080`), so the wrapper
records a request that started while the user was opted out. Likewise, `startSessionRecording()` defaults
to `resumeCurrent: true` (`PostHogSDK.swift:4021-4023`), so the wrapper records a request that started
while replay was explicitly stopped or ran across `stopSessionRecording()` and `startSessionRecording()`.
The `URLSession` hook already conforms to the explicit-stop rule by stopping the hook and clearing
`samplesByTask` (`PostHogSessionReplayNetworkPlugin.swift:51-61`, `URLSessionInterceptor.swift:164-168`).

Known divergence, posthog-react-native on iOS at posthog-js `origin/main` `a2666eb79`: it combines its local
option with the cached remote value once, when it sets up the native SDK, and passes the result to it as the
local option (`packages/react-native/src/posthog-rn.ts:4777-4793`, `:4963`). When replay stops and starts
again, it does not read the value again (`:4716-4741`). If the cached value was off at that setup, capture
stays off until the native SDK is set up again, normally at the next app launch. This holds even when a new
remote config turns the value on. On Android (PostHog/posthog-js#6313, `4afbf591b`,
`packages/react-native/src/posthog-rn.ts:4889`), posthog-react-native forwards only the local
`captureNetworkTelemetry` option to `@posthog/react-native-plugin` (`3.2.0+`), letting `posthog-android`
(`4.4.2+`) evaluate the live remote `capturePerformance` gate.

Known divergence, posthog-react-native on Android (PostHog/posthog-js#6313, `4afbf591b`, posthog-android
`4.4.2`): `PostHogNetworkForwardingInterceptor` selects between `PostHogOkHttpInterceptor(true)` and
`PostHogOkHttpInterceptor(false)` when a request starts
(`packages/react-native-plugin/android/src/main/java/com/posthogreactnativeplugin/PostHogNetworkForwardingInterceptor.kt:15-27`),
because `PostHogOkHttpInterceptor.captureNetworkTelemetry` is fixed at construction. Remote config, active
replay, opt-out, and lifecycle generation are still checked at completion, so only a mid-flight local flag flip
continues using the start-time delegate. A JS `setup()` can flip the flag whenever PostHog is already running
natively: after early setup from `AndroidManifest` (only once JS has opted the project in on an earlier launch,
`PostHogEarlySetup.kt:136-142`), after setup by app code, after a JS reload, or when a new JS client for the
same project replaces an earlier one, with or without `shutdown()` on the earlier one
(`packages/react-native/src/posthog-rn.ts:1222-1224`, `:3408-3410`). The flag starts as `true`
(`PostHogNetworkForwardingInterceptor.kt:19`), and applying the JS option to a running instance does not
itself change the lifecycle generation (`PosthogReactNativePluginModule.kt:304`, `:1291-1293`). When the
running instance belongs to another project, or the plugin set it up with another host, `setup()` can only
turn the flag off (`:188-191`, `:1162-1172`). So a request that started before the JS option turned capture
off is still recorded if the other gates are open when its response headers arrive and when it completes.

The posthog-android explicit-stop divergence above also applies to posthog-react-native on Android at
`posthog-android` `4.4.2`, because it uses the same interceptor. All three orderings are recorded.
PostHog/posthog-android#1105 describes only the first one: a request that starts while replay is explicitly
stopped and whose headers arrive after replay starts again.

Known divergence, posthog-ios `origin/main` `bbdafdaad`: when a gate is closed at completion, the
interceptor returns before it removes the stored sample (`URLSessionInterceptor.swift:78-80`). If the plugin
was not stopped, as when the app turned the local option off, the sample stays. After the gates open again,
the next request that starts or completes makes the SDK record the old one, without `duration` (`:150-162`).
This late path checks the gates when it records (`:140-143`), not when the request ended. So a request that
ended while a gate was closed is recorded after the gate opens. When the hook does not see its end, this
breaks the rule for late records above.

Known divergence, posthog-ios `origin/main` `bbdafdaad`: the plugin's gate does not read the remote value.
The SDK applies that value when it starts or stops the plugin. A remote config load looks only at the plugin
types that the local options allow (`PostHogReplayIntegration.swift:2577-2592`,
`PostHogSessionReplayConfig.swift:161-163`). So when the app turned the local option off and a config then
sets the remote value to off, the plugin is not stopped. When the app turns the local option on again, the
SDK records while the remote value is off. This lasts until the next config load or until recording
restarts. The opposite case exists too. The SDK installs its plugins when recording starts
(`PostHogReplayIntegration.swift:424-437`) or when a config loads (`:2577-2597`). So when the local option
is off at the start of a recording and the app turns it on while replay records, the SDK records no requests
until the next config load or the next recording start.

#### Scenario: All gates are open
- **GIVEN** the local option is on, the remote value is on and session replay is active
- **AND** the app is in the foreground
- **WHEN** a request starts and completes
- **THEN** the SDK records it

#### Scenario: The app sets no local option
- **GIVEN** the app does not set the local option, the remote value is on and session replay is active
- **WHEN** a request starts and completes
- **THEN** the SDK records it

#### Scenario: The local option is off
- **GIVEN** the local option is off, the remote value is on and session replay is active
- **WHEN** a request completes
- **THEN** the SDK does not record it

#### Scenario: The remote value is off
- **GIVEN** the local option is on, the remote value is off and session replay is active
- **WHEN** a request completes
- **THEN** the SDK does not record it

#### Scenario: Session replay is not active
- **GIVEN** the local option and the remote value are on
- **AND** session replay is not active, because the session is sampled out, a linked flag does not match, or recording was stopped
- **WHEN** a request completes
- **THEN** the SDK does not record it

#### Scenario: The remote value changes after setup
- **GIVEN** the SDK was set up with the remote value on, and it records requests
- **WHEN** a remote config reload sets the remote value to off
- **AND** another request starts and completes after the reload
- **THEN** the SDK does not record that request

#### Scenario: The remote value turns on after setup
- **GIVEN** the SDK was set up with the remote value off, the local option is on and session replay is active
- **WHEN** a remote config reload sets the remote value to on
- **AND** a request starts and completes after the reload
- **THEN** the SDK records that request

#### Scenario: A gate closes while a request runs
- **GIVEN** a request that starts while all three gates are open
- **WHEN** a remote config reload sets the remote value to off, or session replay stops, and that gate is still closed when the request completes
- **THEN** the SDK does not record that request

#### Scenario: A gate closes and opens again before a late record
- **GIVEN** an SDK that cannot see the end of a request
- **AND** a first request that starts while all three gates are open
- **WHEN** the app turns the local option off and then on again, and the first request completes
- **AND** a second request, whose end the hook sees, starts and completes
- **AND** the SDK then makes its late records
- **THEN** the SDK does not record the first request
- **AND** the SDK records the second request

#### Scenario: A request starts while the user is opted out
- **GIVEN** the local option and the remote value are on, and the user is opted out
- **WHEN** a request starts
- **AND** `optIn()` starts session replay before the request completes
- **THEN** the SDK does not record that request

#### Scenario: A request starts before setup with a stored opt-out
- **GIVEN** the stored opt-out state is opted out, and request A is running before `setup()`
- **AND** the local option and the remote value are on
- **WHEN** `setup()` runs, the app calls `optIn()`, and session replay records
- **AND** request B starts and completes, and then request A completes
- **THEN** the SDK records request B
- **AND** the SDK does not record request A

#### Scenario: A request starts before setup and the configuration starts opted out
- **GIVEN** no stored opt-out state and a configuration that starts opted out, and request A is running before `setup()`
- **AND** the local option and the remote value are on
- **WHEN** `setup()` runs, the app calls `optIn()`, and session replay records
- **AND** request B starts and completes, and then request A completes
- **THEN** the SDK records request B
- **AND** the SDK does not record request A

#### Scenario: Only the request that started after the opt-in is recorded
- **GIVEN** the local option and the remote value are on, the user is opted out, and request A is running
- **WHEN** `optIn()` is called and session replay records
- **AND** request B starts and completes, and then request A completes
- **THEN** the SDK records request B
- **AND** the SDK does not record request A

#### Scenario: A request starts while session replay is explicitly stopped
- **GIVEN** the local option and the remote value are on, and session replay was active
- **WHEN** the app calls `stopSessionRecording()`, sends a request, and calls `startSessionRecording()` before the request completes
- **AND** the request completes
- **THEN** the SDK does not record that request

#### Scenario: Session replay is explicitly stopped while a request is running
- **GIVEN** the local option and the remote value are on, and session replay is active
- **WHEN** a request starts, and the app calls `stopSessionRecording()` and then `startSessionRecording()` while the request is still running
- **AND** the request completes
- **THEN** the SDK does not record that request

#### Scenario: A request completes while capture is paused
- **GIVEN** an SDK that pauses capture in the background, and a request that starts while the app is in the foreground
- **WHEN** the request completes while the app is in the background
- **THEN** the SDK records it later without `duration`, or does not record it

### Requirement: Remote network timing value

The SDK SHALL read the remote value from `capturePerformance` in the remote config (see
`remote-config`) as follows:

| `capturePerformance` | Network timing |
| --- | --- |
| `true` | on |
| `false` | off |
| An object with `network_timing: true` | on |
| An object with `network_timing` set to `false`, missing, or not a boolean | off |
| Missing, `null`, or any other type | off |

When no remote config is loaded, the value SHALL be off. A config that the SDK restored from its disk
cache counts as loaded, so its value applies until a newer remote config replaces it. This SHALL hold for
an off value too: the SDK keeps it off after a relaunch.

Only the remote config endpoint changes the value. A feature flags response SHALL NOT change it, also when
it carries `capturePerformance`. `remote-config` lets some SDKs reuse config fields from a flags response.
Network timing does not use them.

`capturePerformance` is project-scoped config, not user-scoped state. `reset()` SHALL NOT clear the cached
value or turn it off. Requests after `reset()` use the same value until a newer remote config changes it.

Reference: posthog-ios `origin/main` `bbdafdaad`
(`PostHog/Replay/Plugins/Network/PostHogSessionReplayNetworkPlugin.swift:76-94` reads the value;
`PostHog/Replay/PostHogReplayIntegration.swift:424-441` applies the cached config when recording starts;
`PostHog/PostHogRemoteConfig.swift:264-270` writes the config only from the remote config endpoint;
`:1468-1471` and `PostHog/PostHogStorage.swift:536` keep it across `reset()`). posthog-android `origin/main` `0175fcc83` (`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:41-44`
is off before setup or config; `posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:180`
defaults `captureNetworkTiming` to `false`, `:781-795` reads a boolean or a map with a boolean
`network_timing`, caches `Boolean` and `Map` values including `false`, and removes the cache entry for
`null` or other types so off survives a relaunch, `:797-801` preloads the cached value on startup, `:931`
exposes `isCaptureNetworkTimingEnabled()`, `:933` (`executeFeatureFlags`) does not touch
`captureNetworkTiming` on a `/flags` response, and `:2142-2154` together with
`posthog/src/main/java/com/posthog/PostHog.kt:3083` keeps the in-memory and cached value across
`reset()`). posthog-flutter `origin/main` `43b46e886` delegates to the embedded native SDK
(`posthog_flutter/darwin/posthog_flutter/Sources/posthog_flutter/PosthogFlutterPlugin.swift:171`,
`posthog_flutter/android/src/main/kotlin/com/posthog/flutter/PosthogFlutterPlugin.kt:568-572`; apps
resolving a posthog-android release older than `038fefd99` in Flutter's `[4.4.0,5.0.0)` range get the
older Android reading until they upgrade posthog-android). posthog-js `origin/main` `a2666eb79`
(`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:171-176` reads a boolean
and an object with a boolean `network_timing` the same way, and an unset value is off at `:765-788`;
`packages/browser/src/posthog-core.ts:4103-4109` and `:4141-4143` keep the replay config, which holds the
value, across `reset()`; `packages/core/src/posthog-core.ts:1042-1060` copies only the replay off switch
from a flags response).

Covering test: posthog-ios `PostHogTests/PostHogSessionReplayPluginTest.swift:60-145` (no config, missing
key, `true`, `false`, object, empty object, object without the key) and
`PostHogTests/PostHogRemoteConfigTest.swift:1148-1164` (`reset()`). posthog-android
`posthog/src/test/java/com/posthog/PostHogOkHttpInterceptorTest.kt:287-351`,
`posthog/src/test/java/com/posthog/internal/PostHogRemoteConfigTest.kt:935-953`, `:1415-1460`,
`:1513-1531`, `:1590-1613`, `:1733-1967` and `:2047-2113`, and
`posthog-android/src/test/java/com/posthog/android/internal/PostHogSharedPreferencesTests.kt:126-301`.
posthog-js `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:822-854` (the
rows with only a remote value).

Known divergence, posthog-ios `origin/main` `bbdafdaad`: it reads both values with `as? Bool`
(`PostHogSessionReplayNetworkPlugin.swift:83`, `:87-88`). In Swift that cast also accepts the JSON number
`1`, so the number counts as on. The number `2` and the string `"true"` are off, as they should be.

Known divergence, posthog-js `origin/main` `a2666eb79`: it checks the remote value for truth, not for a
boolean (`lazy-loaded-session-recorder.ts:171-176`, `:782-783`). So a value of another type, such as
`network_timing: "false"`, counts as on. This spec keeps the strict rule.

#### Scenario: A boolean is used as is
- **GIVEN** the local option is on and session replay is active
- **WHEN** the remote config holds `"capturePerformance": true`
- **THEN** the SDK records requests
- **WHEN** a later remote config holds `"capturePerformance": false`
- **THEN** the SDK does not record requests

#### Scenario: An object uses network_timing
- **GIVEN** the local option is on and session replay is active
- **WHEN** the remote config holds `"capturePerformance": {"network_timing": true, "web_vitals": false}`
- **THEN** the SDK records requests

#### Scenario: An object with network_timing false is off
- **GIVEN** the previous remote config had network timing on, and the SDK records requests
- **WHEN** a newer remote config holds `"capturePerformance": {"network_timing": false}`
- **AND** another request starts and completes after that config loaded
- **THEN** the SDK does not record that request

#### Scenario: An object without network_timing is off
- **GIVEN** the local option is on and session replay is active
- **WHEN** the remote config holds `"capturePerformance": {"web_vitals": true}`
- **THEN** the SDK does not record requests

#### Scenario: A missing key is off
- **GIVEN** the previous remote config had network timing on
- **WHEN** a newer remote config has no `capturePerformance` key
- **THEN** the SDK does not record requests

#### Scenario: A null value is off
- **GIVEN** the previous remote config had network timing on, and the SDK records requests
- **WHEN** a newer remote config holds `"capturePerformance": null`
- **AND** another request starts and completes after that config loaded
- **THEN** the SDK does not record that request

#### Scenario: A value of another type is off
- **GIVEN** the local option is on and session replay is active
- **WHEN** the remote config holds `"capturePerformance": {"network_timing": "true"}`
- **THEN** the SDK does not record requests

#### Scenario: A string or a number is off
- **GIVEN** the local option is on and session replay is active
- **WHEN** the remote config holds `"capturePerformance": "true"`
- **THEN** the SDK does not record requests
- **WHEN** a later remote config holds `"capturePerformance": 1`
- **THEN** the SDK does not record requests

#### Scenario: A flags response does not change the value
- **GIVEN** the remote config has network timing on, and the SDK records requests
- **WHEN** a feature flags response without a `capturePerformance` key arrives
- **THEN** the SDK still records requests

#### Scenario: A flags response that carries the key does not change the value
- **GIVEN** the remote config has network timing on, and the SDK records requests
- **WHEN** a feature flags response with `"capturePerformance": false` arrives
- **THEN** the SDK still records requests

#### Scenario: The value survives reset
- **GIVEN** the remote config has network timing on, the local option is on and session replay is active
- **WHEN** the app calls `reset()`
- **AND** a request starts and completes before a newer remote config arrives, while session replay is active
- **THEN** the SDK records that request

#### Scenario: The cached value survives reset and a relaunch
- **GIVEN** the last remote config held `"capturePerformance": true`, and the local option is on
- **WHEN** the app calls `reset()`, and the app then starts again
- **AND** a request starts and completes before a newer remote config arrives, while session replay is active
- **THEN** the SDK records that request

#### Scenario: A cached on value applies at launch
- **GIVEN** the last remote config held `"capturePerformance": true`
- **AND** the local option is on and session replay is active after the app starts again
- **WHEN** a request starts and completes before a newer remote config arrives
- **THEN** the SDK records that request

#### Scenario: An off value survives a relaunch
- **GIVEN** the last remote config held `"capturePerformance": false`
- **AND** the local option is on and session replay is active after the app starts again
- **WHEN** a request starts and completes before a newer remote config arrives
- **THEN** the SDK does not record that request

#### Scenario: No network timing value is loaded
- **GIVEN** a cached session replay config and no cached `capturePerformance` value
- **AND** the local option is on and session replay is active
- **WHEN** a request completes before the remote config arrives
- **THEN** the SDK does not record that request
- **AND** the SDK does not record it later, when the config arrives with network timing on

#### Scenario: No remote config is loaded or cached
- **GIVEN** no remote config is cached, and the local option is on
- **WHEN** request A starts and completes after `setup()` and before the first remote config arrives
- **AND** the config arrives with session replay and network timing on, and session replay is active
- **AND** request B starts and completes
- **THEN** the SDK records request B
- **AND** the SDK does not record request A

### Requirement: Request start and duration

The item's `timestamp` SHALL be the time when the request started. `duration` SHALL be a non-negative
integer (`>= 0`) giving the time from that start to the request end, in milliseconds. SDKs SHOULD measure
`duration` with a monotonic clock; any wall-clock-derived `duration` SHALL clamp negative values to `0`.
A value of `0` is valid when the end is visible (for example, a sub-millisecond completion or a clamped
backward clock step), distinct from omitting `duration` when the end is not visible. When the rrweb
event's own `timestamp` is stamped with the request end, it SHALL be greater than or equal to the item's
`timestamp`, so it does not precede the item start when the wall clock steps back.

The start SHALL be the time when the app hands the request to the HTTP client, or the time when the SDK's
hook first sees it. It SHALL be before the client sets up a connection, so the connection setup is part of
`duration`. The wait in the client's queue is part of it too, unless the hook runs only after that wait.

The start and the end SHALL be those of this request, also when the HTTP client serves the response from
its cache. They SHALL NOT be the times of the earlier request that filled the cache.

The request end SHALL be the time when the response is complete, with its body, where the SDK's hook
into the HTTP client reports it. Otherwise it SHALL be the time when the response headers arrive. The
SDK is not required to wrap the response body to see its end. Each SDK SHALL document which of the
two it uses for each HTTP client that it supports, because the same request shows a shorter duration
when the end is the headers.

When the hook sees a request fail, or sees the application close or cancel the response body before it is
complete, the end is the time of that failure, close or cancel (see "Requests without a response").

An SDK that cannot see the end of a request SHALL omit `duration`. It SHALL NOT send `0` in its place.
It MAY record such a request late, or not at all. An error or exception that reaches the hook is a
visible end.

Reference: posthog-ios `origin/main` `bbdafdaad` ends at the complete response
(`PostHog/Replay/Plugins/Network/URLSessionSwizzler.swift:374-384` wraps the completion handler,
`PostHog/Replay/Plugins/Network/URLSessionInterceptor.swift:52-63` takes the start and `:117-120` computes
the duration). It omits `duration` for a task that has no completion handler (`:150-162`). React Native
sends its requests on ios in this way, through a session with a delegate (facebook/react-native v0.79.6
`packages/react-native/Libraries/Network/RCTHTTPRequestHandler.mm:97`, `:103`, with the end at `:173`). So
the items of posthog-react-native have no `duration` there. posthog-ios `origin/main` `bbdafdaad` manual wrappers use monotonic `mach_absolute_time()`
(`PostHog/Replay/Plugins/Network/URLSessionExtension.swift:6-19`, `:26`, `:31`, `:252`, `:255`).
posthog-android `origin/main` `0175fcc83` takes `start` before `chain.proceed(request)`
(`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:54`), records at the headers for
bodyless responses (`HEAD`, `1xx`, `204`, `304` or `Content-Length: 0`, checked by `hasBodyToRead` at
`:311-327`), and otherwise wraps the response body in `PostHogNetworkTimingResponseBody` (`:70-89`;
`posthog/src/main/java/com/posthog/internal/PostHogNetworkTimingResponseBody.kt:12-99`), so `duration`
ends when the body is read to completion (or reaches `contentLength`), fails or is closed early; a body
never read or closed is not recorded. `:187` reads `end` and `:211-212` computes
`eventTimestamp = maxOf(start, end)` and `duration = eventTimestamp - start` (clamping backward clock
steps to `0` and keeping the outer event timestamp at least `start`). `#1089` and `#1090` fixed the
earlier `08300a34e` `sentRequestAtMillis` and cache-hit timing divergence in `android-v4.4.2`, so cache
hits no longer risk triggering the 7-day replay drop (`PostHog/posthog`
`nodejs/src/ingestion/pipelines/sessionreplay/parse-message-step.ts:22`, `:303-306` at `91bf421c3`).
posthog-flutter `origin/main` `43b46e886` takes the start in Dart before the client sends the request,
measures elapsed time with `Stopwatch` (`posthog_dio/lib/src/posthog_dio_adapter.dart:138`,
`posthog_http/lib/src/posthog_http_client.dart:24`,
`posthog_http/lib/src/posthog_http_overrides.dart:327`), clamps negative durations to `0`
(`posthog_flutter/lib/src/posthog_flutter_io.dart:1360`), and ends when the response headers arrive in
all three hooks (`posthog_dio/lib/src/posthog_dio_adapter.dart:48-55,76,137-144`,
`posthog_http/lib/src/posthog_http_client.dart:23-32`,
`posthog_http/lib/src/posthog_http_overrides.dart:85-106,330-344,372-386`). posthog-js ends at the
complete response using monotonic `PerformanceResourceTiming`
(`packages/browser-common/src/replay/network-plugin.ts:522` at `origin/main` `a2666eb79`).

Covering test: posthog-flutter `posthog_dio/test/posthog_dio_adapter_test.dart:488-514` (records when the
response headers arrive, before the response body finishes) and
`posthog_flutter/test/capture_network_request_test.dart:115-125` (clamps negative duration to `0`).
posthog-android `posthog/src/test/java/com/posthog/PostHogOkHttpInterceptorTest.kt:354-366` (start before
chain, duration includes chain wait), `:369-388` (cache hit uses current request's time), `:852-956`
(backward clock jump and mixed clock fallbacks), `:1054-1165` (full body read, slow body, chunked early
close, unread body not recorded, bodyless responses at headers), `:2405-2498` (fixed-length body completion,
cancelled/closed early, backward clock step during body read) and
`posthog/src/test/java/com/posthog/internal/PostHogNetworkTimingResponseBodyTest.kt:67-336` (exhaustion,
partial read, exact `contentLength`, early close, EOF before `contentLength`). posthog-ios
`PostHogTests/NetworkSampleTest.swift:29-52` covers only how a given start and duration are written.

Known divergence, posthog-ios `origin/main` `bbdafdaad`: `URLSessionInterceptor.swift:52`, `:82` and
`:118-120` subtract wall-clock `Date` values with no clamp, so a backward clock step yields a negative
`duration`. `PostHog/posthog` (`frontend/src/lib/utils/durations.ts:6-16` at `origin/master` `91bf421c3`)
renders a negative duration verbatim (for example `"-50ms"`). The manual wrappers
(`URLSessionExtension.swift:6-19`) use `mach_absolute_time()` and conform.

Known divergence, posthog-ios `origin/main` `bbdafdaad`: an item can have no `duration` although the SDK
sees the end, when requests overlap. Each time that a task is created or completes
(`URLSessionInterceptor.swift:69`, `:96`), `finishAll()` records every other completed task without an end
(`:150-162`). It can reach a task before the completion handler of that task runs. The handler then finds
no stored sample and returns (`:90-92`). posthog-ios needs a follow-up: `finishAll()` skips a task that
has a wrapped completion handler.

#### Scenario: The hook reports the complete response
- **GIVEN** a hook that reports when the response body is complete
- **WHEN** a request starts at `T`, the headers arrive at `T + 100` ms and the body is complete at `T + 400` ms
- **THEN** the item has `timestamp: T` and `duration: 400`

#### Scenario: The connection setup is part of the duration
- **GIVEN** a request that the app sends at `T`
- **WHEN** the HTTP client waits 80 ms for the connection, and the request ends 120 ms after that
- **THEN** the item has `timestamp: T` and `duration: 200`

#### Scenario: The wait in the client's queue is part of the duration
- **GIVEN** an SDK whose hook sees the request before the HTTP client's queue
- **WHEN** a request starts at `T`, waits 200 ms in the queue, and ends 100 ms after that
- **THEN** the item has `timestamp: T` and `duration: 300`

#### Scenario: The response comes from the cache
- **GIVEN** a response that the HTTP client stored in its cache one day before `T`
- **WHEN** the app sends the same request at `T`, and the client answers it from the cache at `T + 5` ms
- **THEN** the item has `timestamp: T` and `duration: 5`

#### Scenario: The hook reports only the headers
- **GIVEN** a hook that reports only when the response headers arrive
- **WHEN** a request starts at `T`, the headers arrive at `T + 100` ms and the body is complete at `T + 400` ms
- **THEN** the item has `timestamp: T` and `duration: 100`

#### Scenario: The end is not visible
- **GIVEN** a request whose end the SDK cannot see
- **WHEN** the SDK records the request
- **THEN** the item has no `duration` field

#### Scenario: The wall clock steps back while a request is running
- **GIVEN** a request that starts when the wall clock reads `1760000000000` ms
- **WHEN** 300 ms of real time elapse while the wall clock steps back by 350 ms (50 ms before the start time) so that when the request completes it reads `1759999999950` ms
- **THEN** the item's `duration` is `0` (if derived from the wall clock) or `300` (if derived from a monotonic clock), never `-50` or negative
- **AND** if the rrweb event's `timestamp` is stamped with the request end, it is `>= 1760000000000`

### Requirement: Requests without a response

The SDK SHALL record a request that fails before any response arrives, for example on a timeout, a
lost connection, a DNS failure or a cancel, with `responseStatus` omitted. It SHALL NOT send `0`, a
negative number or a made-up status in its place.

A failed request follows the same gate, filter and session rules as any other request. A request whose
end the SDK cannot see can be missing (see "Request start and duration").

A response with an error status, such as 404 or 500, is a response. It SHALL be recorded with that
status.

A request can also fail after the response headers arrived, for example when the connection drops during the
body. When the hook sees such a failure, the SDK SHALL keep the received `responseStatus`, SHALL use the
time of the failure as the end, and SHALL omit `transferSize`. An SDK that ends at the headers does not see
this failure, so this rule asks nothing of it.

The same applies when a hook that observes the response body sees the application close or cancel the
response body before the body is complete (not a bodyless response such as `HEAD`, `1xx`, `204`, `304` or
`Content-Length: 0`, and not a body already read to completion): the SDK SHALL keep the received
`responseStatus`, SHALL use the time of the close or cancel as the end, and SHALL omit `transferSize`.
Hooks that end `duration` at the response headers do not see the close or cancel, so this rule asks
nothing of them.

A redirect response that the HTTP client follows is not the response of the request. When the request fails
after it, before the final response arrives, the SDK SHALL omit `responseStatus`.

Reference: posthog-ios `origin/main` `bbdafdaad`
(`PostHog/Replay/Plugins/Network/URLSessionInterceptor.swift:77-98` records a task that completes with an
error, `:109-113` leaves the status out when there is no HTTP response). When a request fails after a followed
redirect, `URLSession` gives the task no response, so posthog-ios leaves the status out there too. This was
checked with a `URLSession` data task on macOS, not on ios. posthog-android `origin/main` `0175fcc83` catches `IOException` and `RuntimeException` from
`chain.proceed(request)`, records with `response = null` and rethrows
(`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:55-64`). For non-empty response bodies, it
wraps the body in `PostHogNetworkTimingResponseBody` (`:77-80`;
`posthog/src/main/java/com/posthog/internal/PostHogNetworkTimingResponseBody.kt:30-85`), passing
`incomplete = true` on a `source()` failure, read error, EOF before `expectedLength` or early `close()`,
and `incomplete = false` once `totalBytesRead >= expectedLength` or EOF is reached with matching or
unknown length; `:216-223` keeps `responseStatus` and omits `transferSize` when `incomplete` is `true`.
posthog-flutter `origin/main` `43b46e886`
catches send, open, close and cancel errors in all three hooks and records the item without
`responseStatus` (`posthog_dio/lib/src/posthog_dio_adapter.dart:51,56-63,119-127`,
`posthog_http/lib/src/posthog_http_client.dart:28-31`,
`posthog_http/lib/src/posthog_http_overrides.dart:92-97,107-110,381-395`).

Covering test: posthog-android `posthog/src/test/java/com/posthog/PostHogOkHttpInterceptorTest.kt:391-470`
(failed connection, timeout, runtime exception, error status 500, failure after followed redirect),
`:1095-1118` (chunked body closed early), `:1168-1240` (connection drop and read exception during body),
`:2434-2478` (fixed-length body cancelled/closed after partial read, and closed early without reading),
`:2531-2580` (truncated fixed-length body hitting EOF early) and
`posthog/src/test/java/com/posthog/internal/PostHogNetworkTimingResponseBodyTest.kt:178-216`, `:219-302`,
`:339-384`. posthog-flutter `posthog_dio/test/posthog_dio_adapter_test.dart:236-345`,
`posthog_http/test/posthog_http_client_test.dart:137-164` and
`posthog_http/test/posthog_http_overrides_test.dart:523-588,606-708,824-836`. posthog-ios
`PostHogTests/NetworkSampleTest.swift:74-91` covers the omitted field.

Known divergence, posthog-ios `origin/main` `bbdafdaad`: when a request fails or is cancelled after the
response headers arrived, the `URLSession` hook keeps the status, but it sends the announced
`expectedContentLength` as `transferSize` (`URLSessionInterceptor.swift:109-126`). The manual wrappers pass
no response to the record (`PostHog/Replay/Plugins/Network/URLSessionExtension.swift:40-47`), so their
item has no `responseStatus`. (The earlier `posthog-android` `08300a34e` failure divergence was fixed in
`android-v4.4.2`, `#1089`, `#1090`.)

Allowed, posthog-ios `origin/main` `bbdafdaad`: it cannot see the end of a task that has no completion
handler. It records such a task, failed or not, only when another task is created or completes after
it (`URLSessionInterceptor.swift:69`, `:96`, `:150-162`). If no other task follows, it is not recorded.

#### Scenario: The connection fails
- **GIVEN** network timing capture is on and session replay is active
- **WHEN** the app sends a request to a host that cannot be reached, and the SDK's hook sees it fail
- **THEN** the SDK records one item with the request's `name`, `method` and `timestamp`
- **AND** the item has no `responseStatus` field

#### Scenario: The request times out
- **GIVEN** network timing capture is on and session replay is active
- **WHEN** the app sends a request that gets no response, and the SDK's hook sees it time out 10 s after it started
- **THEN** the SDK records one item with `duration: 10000`
- **AND** the item has no `responseStatus` field

#### Scenario: The server answers with an error status
- **GIVEN** network timing capture is on and session replay is active
- **WHEN** the server answers a request with status 500
- **THEN** the SDK records the item with `responseStatus: 500`

#### Scenario: The connection drops during the response body
- **GIVEN** a hook that reports when the response body is complete, and session replay that records
- **WHEN** the app sends a request with a 500-byte body, the server answers with status 200 and `Content-Length: 1000000`, and the connection drops after 10,000 bytes, 300 ms after the request started
- **THEN** the SDK records one item with `responseStatus: 200` and `duration: 300`
- **AND** the item has no `transferSize` field

#### Scenario: The app closes or cancels the response body before it is complete
- **GIVEN** a hook that reports when the response body is complete, and session replay that records
- **WHEN** the app sends a `POST` request with a 500-byte body, the server answers with status 200 and `Content-Length: 1000000`, and the app reads 10 bytes and closes or cancels the response body 250 ms after the request started
- **THEN** the SDK records one item with `responseStatus: 200` and `duration: 250`
- **AND** the item has no `transferSize` field

#### Scenario: The request fails after a redirect
- **GIVEN** `https://api.example.com/old` answers with a 302 redirect to `https://down.example.com/new`, and no connection to `down.example.com` is possible
- **WHEN** the app requests `https://api.example.com/old`, the HTTP client follows the redirect, and the SDK's hook sees the request fail
- **THEN** the SDK records one item with `name: "https://api.example.com/old"`
- **AND** the item has no `responseStatus` field and no `transferSize` field

### Requirement: Transfer size

`transferSize` SHALL be the sum, in bytes, of the request and response body sizes that the HTTP client
reports. A body that does not exist counts as 0, also when a header names a size for it, as in a `HEAD` or
uncached `304` response. The SDK SHALL omit `transferSize` when the size of either body is unknown, or when
the sum is not greater than 0. The only exception is the `0` of a cache hit, as described next.

When the hook sees a request fail, or sees the application close or cancel the response body before it is
complete, the size of its response is unknown, also when the response headers announced one. So its item
has no `transferSize`, also when the request had a body.

`transferSize: 0` is reserved for a cache hit. An SDK MAY send `0`, in place of the sum, when its HTTP
client reports that the response body came from its cache. It SHALL NOT send `0` for any other response.
An SDK whose HTTP client has no cache signal never sends `0`.

The replay player does not show a mobile cache hit yet. It shows no size for `0`. It labels an item as
cached only when `decodedBodySize` is also greater than 0, or when the item also has a response body
(PostHog/posthog `frontend/src/scenes/session-recordings/apm/performance-event-utils.ts:372-398`, `:429`
and `frontend/src/scenes/session-recordings/apm/playerInspector/ItemPerformanceEvent.tsx:518-521` at
`91bf421c3`). A timing item has neither, so the player needs a change first.

Reference: posthog-ios `origin/main` `bbdafdaad`
(`PostHog/Replay/Plugins/Network/URLSessionInterceptor.swift:122-126` sets the size only when it is
greater than 0). posthog-android `origin/main` `0175fcc83`
(`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:218-222` omits `transferSize` when
`incomplete` is `true`; `:292-309` returns `0` only when `response.cacheResponse != null` and either
`networkResponse == null` or `networkResponse.code == HTTP_NOT_MODIFIED`, treats `HEAD` response size as
`0`, and returns `null` when either size is `< 0` or the total is `<= 0`).
posthog-flutter `origin/main` `43b46e886` omits `transferSize` when it is `null` or not greater than `0`
(`posthog_flutter/lib/src/posthog_flutter_io.dart:1361-1362`,
`posthog_flutter/darwin/posthog_flutter/Sources/posthog_flutter/PosthogFlutterPlugin.swift:1388-1390`,
`posthog_flutter/android/src/main/kotlin/com/posthog/flutter/SnapshotSender.kt:132-134`) and counts the
response body of `HEAD` and `304` as `0` (`posthog_dio/lib/src/posthog_dio_adapter.dart:168-170`,
`posthog_http/lib/src/posthog_http_client.dart:62-65`,
`posthog_http/lib/src/posthog_http_overrides.dart:410-412`).

Covering test: posthog-android `posthog/src/test/java/com/posthog/PostHogOkHttpInterceptorTest.kt:473-566`
(known response, request plus response, chunked, 204, `HEAD` with `Content-Length`, failed request with
body, conditional `304` returning `0`, conditional `200` with a new 2,048-byte body), `:995-1012` (request
body of unknown length), `:1074-1091` (slow body with known size), `:1095-1118` (chunked body closed
early), `:2405-2478` (fixed-length completion, cancelled/closed early) and `:2531-2609` (truncated
fixed-length body, transparently gzipped response with unknown length). posthog-flutter
`posthog_flutter/test/capture_network_request_test.dart:85-113`,
`posthog_dio/test/posthog_dio_adapter_test.dart:532-627`,
`posthog_http/test/posthog_http_client_test.dart:194-286` and
`posthog_http/test/posthog_http_overrides_test.dart:868-970`. posthog-ios
`PostHogTests/NetworkSampleTest.swift:93-106` shows that the sample type itself keeps a `0`, so only the
interceptor applies the rule.

Known divergence, posthog-android `origin/main` `0175fcc83`: an uncached `304` response with a
`Content-Length` header reports that length instead of omitting `transferSize`. `hasBodyToRead`
(`PostHogOkHttpInterceptor.kt:319`) skips wrapping `304`, and `transferSizeOf` (`:296-308`) returns `0`
only when `response.cacheResponse != null` and checks only `request.method == "HEAD"` at `:302`. (The
earlier `08300a34e` gaps for non-cache empty responses, rejected cache copies and `-1` unknown lengths were
fixed in `android-v4.4.2`, `#1089`, `#1090`.)

Known divergence, posthog-flutter `origin/main` `43b46e886`: when one body size is known and the other is
unknown (`null` or `-1`), all three hooks count the unknown side as `0` and send the known size alone
(`posthog_dio/lib/src/posthog_dio_adapter.dart:162-163`,
`posthog_http/lib/src/posthog_http_client.dart:66-67`,
`posthog_http/lib/src/posthog_http_overrides.dart:413-414`).

Known divergence, posthog-ios `origin/main` `bbdafdaad`: it also sends a sum when one size is unknown.
`expectedContentLength` is -1 when the length is unknown, and the interceptor adds it
(`URLSessionInterceptor.swift:122-126`; the manual wrappers do the same at
`URLSessionExtension.swift:263-266`). A 100-byte request body with a response of unknown length gives 99. A
failed request with a 100-byte body gives 100, because a missing response counts as 0. When a request fails
or is cancelled after the headers, the interceptor adds the announced length, although the body did not
arrive. A response to a `HEAD` request counts as its `Content-Length`, although it has no body, and neither
`URLSessionInterceptor.swift:122-126` nor `URLSessionExtension.swift:263-266` special-cases `304`. The
request size comes only from `httpBody`, so a body that the app sends as a stream or through an upload task
counts as 0.

#### Scenario: A response with a known size
- **GIVEN** a request with no body
- **WHEN** the response reports a 2,048-byte body
- **THEN** the item has `transferSize: 2048`

#### Scenario: A request with a body
- **GIVEN** a request with a 100-byte body
- **WHEN** the response reports a 2,048-byte body
- **THEN** the item has `transferSize: 2148`

#### Scenario: The response size is unknown
- **GIVEN** a request with a 100-byte body
- **WHEN** the server sends a chunked response, and the HTTP client reports no length for it
- **THEN** the item has no `transferSize` field

#### Scenario: A failed request with a body
- **GIVEN** a request with a 100-byte body
- **WHEN** the request fails before any response arrives, and the SDK records it
- **THEN** the item has no `transferSize` field

#### Scenario: An empty response
- **GIVEN** a request with no body
- **WHEN** the server answers with status 204 and no body, and the response did not come from a cache
- **THEN** the item has no `transferSize` field

#### Scenario: A response to a HEAD request
- **GIVEN** a `HEAD` request with no body
- **WHEN** the server answers with status 200 and `Content-Length: 2048`
- **THEN** the item has no `transferSize` field

#### Scenario: An uncached 304 response with Content-Length omits transferSize
- **GIVEN** a `GET` request with no request body
- **WHEN** the server answers with an uncached status `304` response carrying `Content-Length: 2048`
- **THEN** the item has `responseStatus: 304`
- **AND** the item has no `transferSize` field (not `2048` and not `0`)

#### Scenario: The server replaces the cached copy
- **GIVEN** an SDK that sends `0` for cache hits, and a cached copy that the HTTP client must check with the server
- **WHEN** the server answers that check with status 200 and a new 2,048-byte body
- **THEN** the item has `transferSize: 2048`

### Requirement: Recorded URL

By default, `name` SHALL be the URL of the request that the app sent, with its query string and without its
fragment.

The SDK SHALL record only requests with an `http` or `https` URL. It SHALL NOT record a request with another
scheme, such as `data:` or `file:`, because such a URL can hold the content itself or a local path.

A WebSocket connection is not such a request. The SDK SHALL NOT record it, also when the HTTP client changes
its `ws` or `wss` URL to `http` or `https` before the hook sees it.

The SDK SHALL remove the user name and the password (`user:password@`) and the fragment (`#fragment`) from
the URL before it records the item. HTTP never sends the fragment to the server, and a fragment can hold
client-side state or tokens. By default the SDK SHALL keep the rest of the URL, including the query string,
as the app sent it. An SDK MAY offer an option that redacts query values, and MAY let the app rewrite the
URL or drop the item before it is queued (see `session-replay-privacy`).

This spec owns the recorded URL of a mobile network item. `session-replay-privacy` owns the URL rules for
the browser.

When the HTTP client follows redirects for the app, the SDK SHALL record one item for the app's
request, with the original URL and the status of the final response.

Reference: posthog-android `origin/main` `0175fcc83`
(`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:48`, `:153` skips `Upgrade: websocket`
ignoring letter case, and `:209` strips `username` and `password` from `request.url` while keeping the
query string and fragment). posthog-ios `origin/main`
`bbdafdaad` (`PostHog/Replay/Plugins/Network/URLSessionInterceptor.swift:44-63` reads the URL from
`originalRequest`, `:109-113` the status from the task's final response). posthog-flutter `origin/main`
`43b46e886` (`posthog_flutter/lib/src/posthog_flutter_io.dart:1356,1368-1369` removes `userInfo`, whether
`user:password@` or `user@`, before calling native, and removes the fragment in all three hooks at
`posthog_dio/lib/src/posthog_dio_adapter.dart:148`,
`posthog_http/lib/src/posthog_http_client.dart:49` and
`posthog_http/lib/src/posthog_http_overrides.dart:116,315,400`). Browser
`PerformanceResourceTiming.name` excludes fragments too (Fetch standard, "finalize and report timing",
serializing the URL with the exclude-fragment flag set).

The scheme rule matches posthog-js when it records only the timing. It then reads the browser's performance
entries (`packages/browser-common/src/replay/network-plugin.ts:98-109`, `:149-178` at `origin/main`
`a2666eb79`), and the Fetch standard reports the timing of a request only when its URL has an HTTP(S) scheme
(https://fetch.spec.whatwg.org/, "fetch response handover"). It wraps `fetch` and XHR only to record headers
or bodies (`:1193-1211`), which this spec does not cover. posthog-android meets the scheme rule, because
OkHttp refuses a URL with another scheme (`HttpUrl.kt:1245-1256` at OkHttp 4.12.1).

posthog-js records no WebSocket connection either. It has no hook for one. A browser reports the timing only
for a request that has an initiator type (Fetch standard, "fetch response handover"), and the WebSockets
standard sets none (https://websockets.spec.whatwg.org/, "establish a WebSocket connection").

Covering test: posthog-android `posthog/src/test/java/com/posthog/PostHogOkHttpInterceptorTest.kt:569-612`
(WebSocket upgrade and `Upgrade` header in any letter case), `:615-624` (query kept and fragment kept),
`:627-641` (`user:password@` and `user@` removed) and `:644-684` (followed redirect keeps original URL,
final status, both hops, no target URL or credentials). posthog-flutter
`posthog_flutter/test/capture_network_request_test.dart:72-83` (user name
and password removed), `posthog_dio/test/posthog_dio_adapter_test.dart:211-220`,
`posthog_http/test/posthog_http_client_test.dart:112-126` and
`posthog_http/test/posthog_http_overrides_test.dart:627-639` (query kept, fragment removed), and
`posthog_http/test/posthog_http_overrides_test.dart:807-822` (one sample on a followed redirect). None for
the scheme. One posthog-ios test expects the opposite of the scheme rule
(`PostHogTests/PostHogReplayCaptureTouchesTest.swift:728` sends a `data:` URL and expects an item).

posthog-android and posthog-flutter remove the user name and the password, while posthog-ios and posthog-js
do not. The posthog-js cleaning step does not remove them
(`packages/browser-common/src/replay/network-config.ts:309-310` at `origin/main` `a2666eb79`).
posthog-unity, which is out of scope, removes them in its manual API, together with the query string and
the fragment (`com.posthog.unity/Runtime/SessionReplay/NetworkTelemetry.cs:123-151` at `origin/main`
`c6b7a6ab6`).

posthog-js lets the app rewrite or drop an item with `maskCapturedNetworkRequestFn`
(`packages/browser-common/src/replay/network-config.ts:312-368` at `origin/main` `a2666eb79`).

Known divergence, posthog-android `origin/main` `0175fcc83`: it removes `user:password@` and `user@`,
but still records the URL fragment (`PostHogOkHttpInterceptor.kt:209`, asserted by
`PostHogOkHttpInterceptorTest.kt:615-624`). (The earlier `08300a34e` credential and WebSocket upgrade gaps
were fixed in `android-v4.4.2`, `#1089`, `#1090`.)

Known divergence, posthog-ios `origin/main` `bbdafdaad`: it records the URL with its user name, password
and fragment (`URLSessionInterceptor.swift:44-63`; the manual wrappers do the same at
`URLSessionExtension.swift:257`).

Known divergence, posthog-ios `origin/main` `bbdafdaad`: the manual wrappers that take a URL or resume data
do not pass on the request (`PostHog/Replay/Plugins/Network/URLSessionExtension.swift:72-74`, `:136-142`,
`:208-214`, `:225-231`), so `name` comes from the response (`:257`). After a redirect it is the final URL,
which can be a signed URL with a credential in its query string. When the request fails there is no
response, and `name` is empty.

Known divergence, posthog-ios `origin/main` `bbdafdaad`: the `URLSession` hook records a request with any
scheme. It stores the URL without a check (`URLSessionInterceptor.swift:62`), and its URL filter skips only
requests to the PostHog host (`PostHogSessionReplayNetworkPlugin.swift:99`). The manual wrappers do not check
the scheme either (`URLSessionExtension.swift:257`). posthog-ios needs a follow-up, which must also move the
test above to an `http` URL.

Known divergence, posthog-flutter `origin/main` `43b46e886`: none of the three hooks checks the URL scheme
or skips a WebSocket upgrade (`posthog_dio/lib/src/posthog_dio_adapter.dart:54-63,140-156`,
`posthog_http/lib/src/posthog_http_client.dart:27-33`,
`posthog_http/lib/src/posthog_http_overrides.dart:85-110,372-406`). A URL with another scheme that the
client refuses is recorded in `catch` as a failed request with that URL, and `WebSocket.connect` under
`PostHogHttpOverrides.install()` runs an `http` or `https` upgrade through `HttpClient` and is recorded
with status 101.

#### Scenario: A request with another scheme is not recorded
- **GIVEN** an HTTP client that can load a `data:` URL, such as `URLSession`
- **AND** network timing capture is on and session replay is active
- **WHEN** the app sends a request to `data:text/plain;base64,c2VjcmV0` through the hooked client, and it completes
- **AND** the app then sends a request to `https://api.example.com/users` through the same client, and it completes
- **THEN** the SDK records no item for the `data:` request
- **AND** no queued replay record holds `c2VjcmV0`
- **AND** the SDK records one item for the `https` request

#### Scenario: A WebSocket connection is not recorded
- **GIVEN** network timing capture is on and session replay is active
- **WHEN** the app opens a WebSocket connection to `wss://api.example.com/socket?token=abc123` through the hooked client, and the connection closes
- **AND** the app then sends a request to `https://api.example.com/users` through the same client, and it completes
- **THEN** the SDK records no item for the WebSocket connection
- **AND** no queued replay record holds `abc123`
- **AND** the SDK records one item for the `https` request

#### Scenario: The query string is kept
- **WHEN** the app sends a request to `https://api.example.com/items?page=2`
- **THEN** the item has `name: "https://api.example.com/items?page=2"`

#### Scenario: The fragment is removed
- **WHEN** the app sends a request to `https://api.example.com/items?page=2#access_token=secret`
- **THEN** the item has `name: "https://api.example.com/items?page=2"`
- **AND** no queued replay record holds `secret`

#### Scenario: The app rewrites the URL
- **GIVEN** an SDK that lets the app rewrite the URL, and an app that removes `token` from the query string
- **WHEN** the app sends a request to `https://api.example.com/items?page=2&token=abc123`
- **THEN** the queued item has `name: "https://api.example.com/items?page=2"`
- **AND** no queued replay record holds `abc123`

#### Scenario: The user name and password are removed
- **WHEN** the app sends a request to `https://user:secret@api.example.com/items?page=2`
- **THEN** the item has `name: "https://api.example.com/items?page=2"`

#### Scenario: A user name without a password is removed
- **WHEN** the app sends a request to `https://TOKEN@api.example.com/items`
- **THEN** the item has `name: "https://api.example.com/items"`
- **AND** no queued replay record holds `TOKEN`

#### Scenario: A redirect is followed
- **GIVEN** a hook that reports when the response body is complete
- **AND** `https://api.example.com/old` answers with a 302 redirect to `https://api.example.com/new`, which answers with status 200
- **WHEN** the app requests `https://api.example.com/old` at `T` and the HTTP client follows the redirect
- **AND** the 302 takes 50 ms, and the final response is complete 70 ms after it
- **THEN** the SDK records one item with `name: "https://api.example.com/old"`, `responseStatus: 200`, `timestamp: T` and `duration: 120`

#### Scenario: A redirect does not add a credential to the recording
- **GIVEN** `https://user:secret@api.example.com/a` answers with a 302 redirect to `https://cdn.example.com/b?sig=abc123`
- **WHEN** the app requests `https://user:secret@api.example.com/a` and the HTTP client follows the redirect
- **THEN** the item has `name: "https://api.example.com/a"`
- **AND** no queued replay record holds `secret` or `abc123`

### Requirement: Own ingestion requests

A filter for the SDK's own PostHog ingestion requests SHALL match the configured PostHog host and the
ingestion paths together. A request is on the PostHog host when its scheme, host name and port are equal to
those of the configured host. The comparison ignores the letter case of the host name. A missing port means
the default port of the scheme. The ingestion paths are the snapshot endpoint, `/batch`, `/e/` and `/i/`,
after any path prefix of the configured host. The SDK SHALL still record a request to another host with the
same path, and a request to any other path on the PostHog host.

A request matches a listed path when its own path, after the host's path prefix, equals the listed path or
continues it at a `/`. So `/i/v1/analytics/events` matches `/i/`, and `/batches` does not match `/batch`. A
missing `/` at the end makes no difference: `/e` matches `/e/`. A query string makes no difference either.
When the host has a path prefix, a path that does not start with it matches no listed path.

When the SDK's own requests go through the HTTP client that it hooks, the SDK SHALL NOT record its own
PostHog ingestion requests. Without the filter, each recorded upload makes a new `$snapshot`, which makes
a new upload.

An SDK whose own requests do not go through the hook is not required to filter. Two examples are a hook
that the app installs on its own HTTP client, and a managed-layer hook in an SDK that uploads from its
native layer. When the app can also give the hooked client to the SDK for its uploads, the uploads do go
through the hook, and the SDK needs the filter.

Reference: posthog-ios `origin/main` `bbdafdaad`
(`PostHog/Replay/Plugins/Network/PostHogSessionReplayNetworkPlugin.swift:96-111` matches the API host and
the snapshot endpoint, `/batch`, `/e/` and `/i/`; `:113-132` compares the scheme, the host name and the
port; `:134-171` removes the host's path prefix and compares the paths; `:187-195` applies it to each
request). posthog-js `origin/main` `a2666eb79` has a filter for the same reason, and it is always on
(`packages/browser-common/src/replay/network-config.ts:160-184`). Its paths are `/s/`, `/e/`, `/i/` and
`/api/conversations/v1/widget/`, which carries a signed identity, and it has no `/batch` (`:159-160`). No
mobile SDK calls the conversations endpoint, so it is not in the list. A mobile SDK that adds it must add
the path here first. posthog-js matches its paths without the host, so it is not the reference for the host
check. Only when the app sets `rewriteRequestPath`, it also matches the rewritten endpoints, by protocol,
host and path (`packages/browser/src/utils/request-router.ts:142-151`, called at
`network-config.ts:168-170`). posthog-android `origin/main` `0175fcc83` filters own ingestion requests when the app installs the
interceptor on a client given to `PostHogConfig.httpClient`
(`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:154`, `:265-290` matches scheme, host
case-insensitively via OkHttp `HttpUrl`, port, host path prefix, and `config.snapshotEndpoint`, `/batch`,
`/e/` and `/i/`; `docs/getting-started.md:53-69` shows installing it on the app's own client).
posthog-flutter `origin/main` `43b46e886`
sends its uploads from the embedded native SDKs (with native iOS `URLSession` capture turned off at
`posthog_flutter/darwin/posthog_flutter/Sources/posthog_flutter/PosthogFlutterPlugin.swift:402`), so its
Dart hooks do not see them.

Covering test: posthog-ios `PostHogTests/PostHogSessionReplayPluginTest.swift:147-237`. posthog-android
`posthog/src/test/java/com/posthog/PostHogOkHttpInterceptorTest.kt:687-767` (own ingestion paths, custom
snapshot endpoint, other host/port/scheme, path prefix, case-insensitive host) and `:1015-1051` (upload
sent through `PostHogConfig.httpClient` with the interceptor is not recorded). posthog-js
`packages/browser/src/__tests__/extensions/replay/config.test.ts:204-213`.

Known divergence, posthog-ios `origin/main` `bbdafdaad`: when the configured host has a path prefix and the
request path does not start with it, the filter compares the whole path
(`PostHogSessionReplayNetworkPlugin.swift:134-141`, `:103-110`). So with the host
`https://proxy.example.com/ph`, it also drops an app request to `/batch`, `/e/`, `/i/` or the snapshot
endpoint outside `/ph`. posthog-ios needs a follow-up. (The earlier `posthog-android` `08300a34e`
`PostHogConfig.httpClient` gap was fixed in `android-v4.4.2`, `#1089`, `#1090`.)

#### Scenario: The SDK's own upload goes through the hook
- **GIVEN** an SDK whose own uploads go through the hook, with the PostHog host `https://us.i.posthog.com` and the snapshot endpoint `/s/`
- **AND** network timing capture is on and session replay is active
- **WHEN** the SDK sends a `POST` request to each of `https://us.i.posthog.com/batch`, `https://us.i.posthog.com/e/`, `https://us.i.posthog.com/i/` and `https://us.i.posthog.com/s/`
- **THEN** the SDK records none of them

#### Scenario: The PostHog host has a path prefix
- **GIVEN** an SDK whose own uploads go through the hook, with the PostHog host `https://proxy.example.com/ph`
- **WHEN** the SDK sends a `POST` request to each of `https://proxy.example.com/ph/batch` and `https://proxy.example.com/ph/i/`
- **THEN** the SDK records none of them

#### Scenario: Letter case and the default port make no difference to the PostHog host
- **GIVEN** an SDK whose own uploads go through the hook, with the PostHog host `https://us.i.posthog.com`
- **WHEN** the SDK sends a `POST` request to `https://US.I.POSTHOG.COM:443/batch`
- **THEN** the SDK does not record it

#### Scenario: An app request uses another scheme than the PostHog host
- **GIVEN** an SDK that filters its own ingestion requests, with the PostHog host `https://us.i.posthog.com`
- **AND** network timing capture is on and session replay is active
- **WHEN** the app sends a request to `http://us.i.posthog.com/batch`, and it completes
- **THEN** the SDK records it

#### Scenario: A query string or a missing final slash makes no difference
- **GIVEN** an SDK whose own uploads go through the hook, with the PostHog host `https://us.i.posthog.com`
- **WHEN** the SDK sends a `POST` request to each of `https://us.i.posthog.com/e/?compression=gzip` and `https://us.i.posthog.com/e`
- **THEN** the SDK records none of them

#### Scenario: An upload does not cause another upload
- **GIVEN** an SDK whose own uploads go through the hook, with network timing capture on and session replay active
- **WHEN** the SDK uploads one `$snapshot` event, and the app sends no request and shows no change after it
- **THEN** the SDK queues no `rrweb/network@1` event for that upload
- **AND** the SDK makes no other upload because of it

#### Scenario: A path below an ingestion path is an own upload
- **GIVEN** an SDK whose own uploads go through the hook, with the PostHog host `https://us.i.posthog.com`
- **WHEN** the SDK sends a `POST` request to `https://us.i.posthog.com/i/v1/analytics/events`
- **THEN** the SDK does not record it

#### Scenario: A longer path name does not match
- **GIVEN** an SDK that filters its own ingestion requests, with the PostHog host `https://us.i.posthog.com`
- **WHEN** the app sends a request to `https://us.i.posthog.com/batches`
- **THEN** the SDK records it

#### Scenario: An app request with the same path is recorded
- **GIVEN** an SDK that filters its own ingestion requests, with the PostHog host `https://us.i.posthog.com`
- **WHEN** the app sends a request to `https://api.example.com/batch`
- **THEN** the SDK records it

#### Scenario: An app request to another port is recorded
- **GIVEN** an SDK that filters its own ingestion requests, with the PostHog host `http://localhost:8000`
- **WHEN** the app sends a request to `http://localhost:3000/batch`
- **THEN** the SDK records it

#### Scenario: An app request outside the path prefix of the host is recorded
- **GIVEN** an SDK that filters its own ingestion requests, with the PostHog host `https://proxy.example.com/ph`
- **WHEN** the app sends a request to `https://proxy.example.com/batch`
- **THEN** the SDK records it

#### Scenario: Another path on the PostHog host is recorded
- **GIVEN** an SDK that filters its own ingestion requests, with the PostHog host `https://us.i.posthog.com`
- **WHEN** the app sends a request to `https://us.i.posthog.com/flags`
- **THEN** the SDK records it

### Requirement: Delivery and session

The SDK SHALL attribute a request to the session that was current when the request started, or to the
session that was current when it completed. The next two points are about a session that changes on its
own while a request runs, for example at the maximum session length (see `session-manager`):

- An SDK that uses the completion records the request in the new session. It SHOULD then use the request end
  as the event timestamp (see "Network timing wire format").
- An SDK that uses the start SHALL NOT record the request in the new session. It records the request in
  the old session, or drops it.

The SDK SHALL NOT record a request that started before a call to `reset()`, `optOut()` or `close()` (see
`shutdown`) and that it has not recorded yet. A request counts as recorded when the SDK has put it in a
`$snapshot` event and captured that event. A request that still waits in a batch is not recorded yet, so the
SDK SHALL drop it at these calls. The rule also includes a request that completed before the call but is
recorded late (see "Capture gates" and "Request start and duration"). The request goes into neither the old
session nor a new one, also when the user opts in again, or the app calls `setup()` again, before it
completes.

For `reset()` and `close()`, an event that the SDK captured into the delivery queue before the call stays
in the queue and is delivered (see `reset` and `shutdown`), though the SDK MAY discard an event in a replay
buffer that it still holds back, for example until the minimum duration is met (see
`session-replay-ingestion-controls`). For `optOut()`, already-captured queued `$snapshot` events and any
held-back replay buffer events are discarded and SHALL NOT be delivered, even after a subsequent `optIn()`
(see `opt-in`).

Unlike `reset()`, `optOut()` and `close()`, `stopSessionRecording()` keeps pending-data finalization for
completed requests already placed in a replay batch before the stop; requests that started while replay was
explicitly stopped, were still running when `stopSessionRecording()` ran, or completed before
`stopSessionRecording()` without yet being placed in a replay batch follow the explicit-stop rule in
"Capture gates".

Otherwise a request of one user can appear in the recording of the next user. After `close()`, the next
`setup()` can use another project, so a request of one project can appear in the recording of another. The
session at completion does not show this. So the SDK needs to know, when it records a request, that one of
these calls came after the start.

This rule too is decided for this spec, not taken from posthog-js. The posthog-js difference in "Capture
gates" applies to `reset()` and `optOut()` as well.

An SDK with two hooks that can see the same request SHALL record it once. An example is a hybrid SDK whose
managed layer and embedded native SDK both have a hook.

The SDK MAY send one `$snapshot` event for each request, or put several requests, or requests and
other replay records, in one `$snapshot` event. In both cases each item SHALL keep its own
`timestamp`.

Reference: posthog-android `origin/main` `0175fcc83` uses the completion
(`posthog-android/src/main/java/com/posthog/android/replay/PostHogReplayIntegration.kt:1105-1145` reads the
session when it buffers the record and sends the request with the pending touches).
`posthog/src/main/java/com/posthog/PostHog.kt:522`, `:812`, `:818`, `:2060`, `:2067`, `:2105`, `:2116`,
`:3060` and `:3124` increment `config.networkLifecycleGeneration`
(`posthog/src/main/java/com/posthog/PostHogConfig.kt:529`) around `setup()`, `close()`, `optIn()` (when
previously opted out), `optOut()` and `reset()`. `PostHogOkHttpInterceptor.kt:97-114` captures and checks
the instance, config and generation token before sending, wrapping, recording and capturing.
posthog-ios `origin/main` `bbdafdaad` uses the start
(`PostHog/Replay/Plugins/Network/URLSessionInterceptor.swift:52-63`) and drops the record when that session
is no longer the current one (`PostHog/Replay/PostHogReplayIntegration.swift:994-1000`, `:2523-2525`). In a
native app, `reset()` always starts a new session (`PostHog/PostHogSDK.swift:1114`,
`PostHog/PostHogSessionManager.swift:52-54`, `:179-183`), so this check drops the requests that were running
and those that are recorded late, also those of the manual wrappers. `optOut()` stops the hook
(`PostHogSDK.swift:3907`), and the stop removes the stored samples (`URLSessionInterceptor.swift:164-168`).
`close()` stops the hook in the same way (`PostHogSDK.swift:3997`). In a native app it also ends the session
(`:3991`), so the check drops the requests of the manual wrappers.

Both native SDKs drop a batch that still waits when the session changes, and at `optOut()` and `close()`:
posthog-ios `PostHogReplayIntegration.swift:1084-1091`, `:1121-1122` (the capture returns nothing after
`PostHogSDK.swift:3901-3907` and `:3941`, see `:2087-2093`), posthog-android
`PostHogReplayIntegration.kt:1208-1214`. An explicit stop of the recording sends the batch, while the remote
config has replay on (posthog-ios `PostHogReplayIntegration.swift:507-512`, posthog-android
`PostHogReplayIntegration.kt:1215-1245`). They send a network request at once, with the touches that wait, so
it waits in a batch only for a moment.

posthog-flutter `origin/main` `43b46e886` turns the native iOS capture off
(`posthog_flutter/darwin/posthog_flutter/Sources/posthog_flutter/PosthogFlutterPlugin.swift:402`), so only
a hook in its managed layer can record a request there, and sends one `$snapshot` event per request in the
session at completion (`PosthogFlutterPlugin.swift:1391-1398`,
`posthog_flutter/android/src/main/kotlin/com/posthog/flutter/SnapshotSender.kt:98,135-139`).

Covering test: posthog-android
`posthog-android/src/test/java/com/posthog/android/replay/PostHogReplayIntegrationTest.kt:1665-1675` and
posthog-ios `PostHogTests/PostHogReplayCaptureTouchesTest.swift:719-735` (sent in one event with the pending
touches; the ios test uses a manual wrapper);
`posthog/src/test/java/com/posthog/PostHogOkHttpInterceptorTest.kt:1312-1951` (requests spanning
`reset()`, `optOut()`/`optIn()`, `close()`/`setup()`, shared-instance swap, and custom `PostHogInterface`
wrappers; `optIn()` while already opted in keeps the record at `:1498-1513`) and `:2134-2337` (consuming
an old response body after `reset()`, `optOut()`/`optIn()`, `close()`/`setup()`, instance swap, and
`reset()` before headers). None in posthog-ios or posthog-flutter for a request that spans a session
change, `reset()`, `optOut()` or `close()`, none in posthog-android for a session change alone, and none
for a request that two hooks see. For a batch that waits, with touches only: posthog-ios
`PostHogReplayCaptureTouchesTest.swift:484-497` (an explicit stop sends it), `:657-683` (`reset()`) and
posthog-android `PostHogReplayIntegrationTest.kt:1414-1431` (a session change), `:1434-1450` (an explicit
stop sends it), `:1779-1794` (`close()`).

Note, posthog-android `origin/main` `0175fcc83`: the earlier `08300a34e` `reset()`, `optOut()` and
`close()` divergence was fixed in `android-v4.4.2` (`#1089`, `#1090`). Its `stopSessionReplay()`
divergence (`PostHog.kt:3534-3549` does not increment `networkLifecycleGeneration`) is described under
"Capture gates".

Known divergence, posthog-flutter `origin/main` `43b46e886`: none of the three hooks notices `reset()`,
`optOut()` or `close()` while a request runs (`posthog_dio/lib/src/posthog_dio_adapter.dart:48-76`,
`posthog_http/lib/src/posthog_http_client.dart:22-33`,
`posthog_http/lib/src/posthog_http_overrides.dart:85-106,330-346`), and the native plugin attaches the
session that is current when the request completes. So a request that started before `reset()`, `optOut()`
or `close()` is recorded in the new session or project if replay is active again when it completes. Their
`stopSessionRecording()` divergence is described under "Capture gates".

Known divergence, posthog-flutter `origin/main` `43b46e886`: installing `PostHogHttpOverrides.install()`
together with `PostHogHttpClient` or `dio.addPostHog()` (with Dio's default `IOHttpClientAdapter`) records
each request twice (`posthog_http/lib/src/posthog_http_overrides.dart:36-39`, covered as documented
behavior at `posthog_http/test/posthog_http_overrides_test.dart:972-982`).

Known divergence, posthog-ios `origin/main` `bbdafdaad`: the manual wrappers record a request that was
running at `optOut()` in the case that "Capture gates" describes, where the session stays the same after
`optIn()`. Their `stopSessionRecording()` divergence is described under "Capture gates".

Known divergence, posthog-react-native on ios (posthog-js `a2666eb79`, posthog-ios `bbdafdaad`): the
JavaScript layer owns the session, so the native `reset()` starts no new one
(`PostHog/PostHogSessionManager.swift:78-81`, `:179-180`). The native SDK gets the new id at the next
session read in JavaScript (`packages/react-native/src/posthog-rn.ts:3362-3376`), normally with the next
event. A request that was running at `reset()`, or that completed before it and is not recorded yet, is
recorded in the old session when the SDK records it after replay is active again and before that read. It is
not recorded in the new session.

Known divergence, posthog-react-native on iOS and Android (posthog-js `a2666eb79`, PostHog/posthog-js#6313
`4afbf591b`, posthog-ios `bbdafdaad`, posthog-android `4.4.2`): `shutdown()` is the React Native name of
`close()`, and it does not stop the native SDK. `_shutdown()` makes no native call
(`packages/react-native/src/posthog-rn.ts:1201-1257`). Neither the iOS plugin
(`packages/react-native-plugin/ios/PosthogReactNativePlugin.swift`) nor the Android plugin
(`packages/react-native-plugin/android/src/main/java/com/posthogreactnativeplugin/PosthogReactNativePluginModule.kt`)
exposes a `close()` method, so a request running at `shutdown()` is still recorded (tracked in
PostHog/posthog-js#6350).

#### Scenario: Batched records keep their own timestamps
- **GIVEN** an SDK that puts several replay records in one `$snapshot` event
- **WHEN** one event holds a request that started at `T` and a request that started at `T + 50` ms
- **THEN** the items have the timestamps `T` and `T + 50`

#### Scenario: Two hooks see the same request
- **GIVEN** a hybrid SDK with a hook in its managed layer and a hook in its embedded native SDK
- **AND** all gates are open
- **WHEN** the app sends one request that both hooks can see
- **THEN** the SDK records one item for that request

#### Scenario: The session changes while a request runs
- **GIVEN** a request that starts in session A
- **WHEN** session B replaces session A before the request completes, with no call to `reset()`, `optOut()` or `close()`
- **AND** session B records
- **THEN** an SDK that uses the completion records the request in session B
- **AND** an SDK that uses the start does not record the request in session B

#### Scenario: `reset()` is called while a request runs
- **GIVEN** the local option and the remote value are on, and session replay records user A
- **AND** a first request is running
- **WHEN** `reset()` is called, user B is identified, and session replay records user B
- **AND** a second request starts and completes, and then the first request completes
- **THEN** no recording has an item for the first request, neither that of user A nor that of user B
- **AND** the recording of user B has an item for the second request

#### Scenario: `optOut()` and `optIn()` are called while a request runs
- **GIVEN** the local option and the remote value are on, and session replay records
- **AND** a first request is running
- **WHEN** `optOut()` and then `optIn()` are called, and session replay records again
- **AND** a second request starts and completes, and then the first request completes
- **THEN** no recording has an item for the first request
- **AND** the SDK records the second request, in the new session when `optIn()` started one

#### Scenario: `close()` and `setup()` are called while a request runs
- **GIVEN** the local option and the remote value are on, and session replay records for project A
- **AND** a first request is running
- **WHEN** `close()` is called, `setup()` is called with the project token of project B and the local option on, the remote value of project B is on, and session replay records again
- **AND** a second request starts and completes, and then the first request completes
- **THEN** no recording has an item for the first request, neither in project A nor in project B
- **AND** the new recording in project B has an item for the second request

#### Scenario: A request waits in a batch when `reset()` is called
- **GIVEN** an SDK that puts several replay records in one `$snapshot` event, and session replay that records user A
- **AND** no hold on the replay buffer
- **AND** a `$snapshot` event with a first request of user A, that the SDK captured and that is still in the queue
- **AND** a second request of user A that completed and waits in a batch
- **WHEN** `reset()` is called before the SDK captures an event with that batch
- **AND** user B is identified, and session replay records user B
- **THEN** no `$snapshot` event has an item for the second request, neither in the session of user A nor in that of user B
- **AND** the event with the first request is delivered, in the session of user A

#### Scenario: A queued snapshot and a waiting batch are both discarded when `optOut()` is called
- **GIVEN** an SDK that puts several replay records in one `$snapshot` event, and session replay is recording
- **AND** no hold on the replay buffer
- **AND** a `$snapshot` event with a first request has already been captured into the delivery queue
- **AND** a second request has completed and waits in an uncaptured replay batch
- **WHEN** `optOut()` and then `optIn()` are called before the SDK captures an event from that waiting batch
- **AND** session replay records again and the SDK flushes
- **THEN** no delivered `$snapshot` event has an item for the first request or the second request

#### Scenario: A request waits in a batch when `stopSessionRecording()` is called
- **GIVEN** an SDK that puts several replay records in one `$snapshot` event, and session replay that records the current session
- **AND** the remote config has session replay on, and no hold on the replay buffer
- **AND** a completed request item is already placed in a waiting replay batch
- **WHEN** the app calls `stopSessionRecording()` before the SDK captures an event with that batch
- **THEN** the pending replay batch is finalized and delivered with that request item in the stopped session

#### Scenario: `reset()` is called before a completed request is recorded
- **GIVEN** an SDK that can record a request late, and session replay that records user A
- **AND** a first request, of user A, that completes while capture is paused
- **WHEN** `reset()` is called, user B is identified, capture resumes, and session replay records user B
- **AND** a second request starts and completes
- **THEN** no recording has an item for the first request, neither that of user A nor that of user B
- **AND** the recording of user B has an item for the second request

### Requirement: Timing capture fails open

Timing capture SHALL NOT change the outcome of the application's HTTP request. It SHALL NOT turn a
completed response into an error, replace or swallow an error from the HTTP call, or consume or close the
response body.

When reading a request or response body size fails, for example when OkHttp's
`RequestBody.contentLength()` throws an `IOException`, the SDK SHALL omit `transferSize` and record the
rest of the item, or drop the item, and SHALL return the response unchanged.

When building, filtering or queueing a timing item fails, the SDK SHALL drop that item and preserve the
application's response or original HTTP error.

Reference: posthog-flutter `origin/main` `43b46e886` wraps every recording call in `try`/`catch`
(`posthog_flutter/lib/src/posthog.dart:1437-1448`,
`posthog_dio/lib/src/posthog_dio_adapter.dart:140-156`,
`posthog_http/lib/src/posthog_http_client.dart:45-56`,
`posthog_http/lib/src/posthog_http_overrides.dart:330-346`). posthog-ios `origin/main` `bbdafdaad` records
asynchronously on its internal queue without throwing into the task completion handler or manual wrapper
caller (`PostHog/Replay/Plugins/Network/URLSessionInterceptor.swift:58-70,84-97,123`,
`PostHog/Replay/Plugins/Network/URLSessionSwizzler.swift:376-381`,
`PostHog/Replay/Plugins/Network/URLSessionExtension.swift:29-49,254`). posthog-android `origin/main`
`0175fcc83` rethrows the original `IOException` or `RuntimeException`
(`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:55-64`), returns the original response if
wrapping fails (`:76-89`), falls back to `System.currentTimeMillis()` if `dateProvider` throws (`:116-122`),
guards gate checks and recording (`:132-163`, `:183-194`), and rethrows read and `source()` errors
unchanged while catching callback errors
(`posthog/src/main/java/com/posthog/internal/PostHogNetworkTimingResponseBody.kt:30-97`).

Covering test: posthog-android `posthog/src/test/java/com/posthog/PostHogOkHttpInterceptorTest.kt:830-849`
(failing clock), `:875-956` (mixed clock fallbacks), `:959-992` (failing record path preserves response and
original exception), `:1954-2084` (throwing `getConfig()` or logger) and
`posthog/src/test/java/com/posthog/internal/PostHogNetworkTimingResponseBodyTest.kt:339-410` (read and
`source()` exceptions rethrown unchanged, throwing callback never breaks read/close or replaces a read
exception). posthog-flutter `posthog_flutter/test/capture_network_request_test.dart:143-160,211-223`,
`posthog_dio/test/posthog_dio_adapter_test.dart:347-369`,
`posthog_http/test/posthog_http_client_test.dart:166-192` and
`posthog_http/test/posthog_http_overrides_test.dart:729-773` (a throwing recorder or post-response read
preserves the response or original error, and the response body stays readable). None in posthog-ios.
(The earlier `posthog-android` `08300a34e` fail-open divergence was fixed in `android-v4.4.2`, `#1089`,
`#1090`.)

#### Scenario: A body size read failure preserves the HTTP response
- **GIVEN** network timing capture is on and session replay is active
- **WHEN** the app sends a request whose body size lookup throws after the server answers with status 200 and body `"ok"`
- **THEN** the app receives the status 200 response with body `"ok"` unchanged
- **AND** the SDK either records the item with no `transferSize` field or drops the item

#### Scenario: A recording failure preserves a successful HTTP response
- **GIVEN** network timing capture is on and session replay is active
- **AND** an internal failure occurs while building or queueing the timing item
- **WHEN** the app sends a request and the server answers with status 200 and body `"ok"`
- **THEN** the app receives the status 200 response with body `"ok"` unchanged
- **AND** no partial or corrupt `rrweb/network@1` item is queued for that request

#### Scenario: A recording failure preserves the original HTTP error
- **GIVEN** network timing capture is on and session replay is active
- **AND** an internal failure occurs while building or queueing the timing item
- **WHEN** the app sends a request that fails with a connection error
- **THEN** the app receives the original connection error unchanged
- **AND** no partial or corrupt `rrweb/network@1` item is queued for that request
