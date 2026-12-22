## Why

posthog-ios, posthog-android and posthog-flutter (added in PostHog/posthog-flutter#779, #782, #785,
#786 and #787) record the network requests of an app in session replay, with timing only: URL,
method, status, start, duration and size. No capability in `openspec/specs/` covers this.
`remote-config` lists `capturePerformance` as "boolean or object" with no rule for reading it, and
`session-replay-privacy` covers browser headers and bodies only.

Without a contract the mobile SDKs diverged. PostHog/posthog-android#1092 (`038fefd99`, shipped in
`android-v4.4.1` / `core-v7.4.11`), #1089 (`f1257bd62`) and #1090 (`514df088b`, shipped in
`android-v4.4.2` / `core-v7.4.12` at `0175fcc83`) closed most gaps on Android, while differences
remain across the mobile SDKs: `#fragment` removal on iOS and Android, URL credentials, negative
wall-clock `duration` and `transferSize` edge cases on iOS, explicit `stopSessionRecording()` across
iOS manual wrappers, Android and Flutter, and URL schemes, WebSocket upgrades and `optOut()`,
`reset()` and `close()` cancellation in Flutter's hooks.

## What Changes

- **New requirement: Network timing wire format.** The `$snapshot` envelope, the `rrweb/network@1`
  plugin event and the eight item fields.
- **New requirement: Capture gates.** Local option AND remote value AND replay active, checked for
  each request, at least at completion. A request that started while the user was opted out or while
  session replay was explicitly stopped via `stopSessionRecording()` is never recorded, even if
  recording starts or resumes before the request completes. An SDK that records a request late drops
  it when a gate closed since its start.
- **New requirement: Remote network timing value.** A boolean is used as is, an object uses
  `network_timing`, and a missing value or a config that is not loaded means off. A cached value, on or off,
  applies after a relaunch, and `reset()` keeps it. Only the remote config endpoint changes it, not a
  feature flags response.
- **New requirement: Request start and duration.** The start is when the app hands the request to the HTTP
  client, or when the hook first sees it, before the connection setup. The end is the complete response
  where the SDK's hook reports it (or the close time when the response body is closed early or cancelled),
  otherwise the response headers. When present, `duration` is a non-negative integer (`>= 0`), clamping
  negative clock deltas to `0`. A cache hit has its own times.
- **New requirement: Requests without a response.** Recorded, with `responseStatus` omitted. When the hook
  sees a request fail or a response body close early or cancel after the headers arrived, the item keeps
  `responseStatus`, ends `duration` at the failure or close, and omits `transferSize`. The status of a
  redirect that the client followed does not count.
- **New requirement: Transfer size.** The sum of the two body sizes. Omitted when either size is unknown,
  when the response body was not read to completion, or when the sum is not greater than 0. Only a response
  body from the cache can be `0`.
- **New requirement: Recorded URL.** Only `http` and `https` requests are recorded, and no WebSocket
  connection. The original URL with its query string and without its fragment by default, and the final
  status after a redirect. The SDK SHALL remove the user name, password and fragment. It can offer an
  option that redacts query values, or let the app rewrite the URL or drop the item.
- **New requirement: Own ingestion requests.** An SDK whose uploads go through the client that it hooks
  SHALL NOT record them.
- **New requirement: Delivery and session.** One request per event or a batch are both fine. The session is
  the one at the request start or at its completion. A request counts as recorded when the SDK has put it
  in a `$snapshot` event and captured that event; a request waiting in a batch is not recorded yet. A
  request that started before `reset()`, `optOut()` or `close()` and is not recorded yet is never
  recorded, also when it already completed and waits in a batch. Separately, a request that started while
  replay is explicitly stopped, was still running when `stopSessionRecording()` ran, or completed before
  `stopSessionRecording()` without yet being placed in a replay batch is never recorded even after
  `startSessionRecording()`, whereas a request completed and placed in a replay batch before
  `stopSessionRecording()` keeps `stop-session-recording` pending-data finalization. A request that two
  hooks see is recorded once.
- **New requirement: Timing capture fails open.** Timing capture never turns a completed HTTP response
  into an error, replaces or swallows the request's own error, or consumes or closes the response body.
  A body size read failure omits `transferSize` or drops the item; a recording failure drops the item.
- **Hand edit at archive** (no requirement changes there): `openspec/specs/reset/spec.md` (three places),
  `openspec/specs/remote-config/spec.md` (three places) and `openspec/specs/opt-in/spec.md` (one place).
  Where the first two say that `reset()` clears the remote config, they now name network timing as an
  exception, next to replay masking. Where `reset` and `opt-in` keep the queued events, they now say that
  a network request that is not in an event yet is dropped.

Out of scope: request and response headers and bodies, masking callbacks, tracing headers, which HTTP
clients each SDK supports, browser network capture, and an API that the app calls by hand with its own
measured values (`RecordNetworkRequest` in posthog-unity, and direct app calls to
`Posthog().captureNetworkRequest` in posthog-flutter, while Flutter's `posthog_dio` and `posthog_http`
hooks are in scope).

## Capabilities

### New Capabilities

- `session-replay-network-timing`: what a mobile SDK records about a network request in session
  replay, when it records it, and how it sends it.

### Modified Capabilities

No requirement changes, so there is no delta for these. All three got hand edits at archive:

- `reset`: the cleared caches in Behavior and in "State cleared by reset" leave out network timing.
  "Preserve pending outbound events" leaves out a network request that is not in an event yet.
- `remote-config`: the same exception in Behavior, in "Lifecycle behavior" and in Interactions.
- `opt-in`: the data that stays deliverable after `optOut()` leaves out the same request.

## Impact

- **posthog-ios:** matches on the main path for requests that do not overlap. When requests overlap, an item
  can lose its `duration` (V15 in `design.md`). Not yet: the user name, password and fragment in a URL
  (V23, V31), the URL that the manual wrappers record (V10), `transferSize` when one body size is unknown,
  the request fails or is cancelled after the headers, or the response is `HEAD` or a `304` carrying
  `Content-Length` (V8), `responseStatus` in the manual wrappers when a request fails or is cancelled after
  the headers (V26), non-negative clamping of `duration` on a backward wall-clock jump in
  `URLSessionInterceptor` while the manual wrappers already use monotonic `mach_absolute_time()` (V36),
  three cases where the app changes the local option while replay records (V17, V18), a remote value sent as
  the number `1` (V19), opt-out and explicit `stopSessionRecording()` in the manual wrappers when
  `startSessionRecording()` resumes the same session before completion (V21), app requests to an ingestion
  path outside the path prefix of the PostHog host (V25), and requests with a scheme other than `http` and
  `https` (V27). Two differences are accepted: the manual wrappers skip the local option and the remote
  value (V9), and a task without a completion handler is recorded late or not at all (V11).
- **posthog-android:** PostHog/posthog-android#1092 (`038fefd99`, shipped in `android-v4.4.1` /
  `core-v7.4.11`), #1089 (`f1257bd62`) and #1090 (`514df088b`, shipped in `android-v4.4.2` /
  `core-v7.4.12` at `0175fcc83`) aligned
  `posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt` and
  `posthog/src/main/java/com/posthog/internal/PostHogNetworkTimingResponseBody.kt` across almost all
  requirements: remote `capturePerformance` reading and `reset()` retention, start before connection
  setup, non-negative `duration` ending when the response body finishes or closes early, failed and
  incomplete requests, `transferSize` on cache hits and unknown lengths, URL credential removal,
  WebSocket upgrade and own-upload filtering, opt-out at start, `reset()`, `optOut()` and `close()`
  lifecycle cancellation, and fail-open recording. Needs a follow-up for stripping `#fragment` from the
  recorded URL (V31), gating and cancelling requests across explicit `stopSessionReplay()` when
  `startSessionReplay()` runs before completion unless the headers arrive while replay is stopped (V37),
  and omitting `transferSize` on an uncached `304` response that carries `Content-Length` (V38).
- **posthog-flutter:** shipped at `43b46e886` (`posthog_flutter`, `posthog_dio` and `posthog_http`).
  It matches on the main path, removes `user:password@` and `#fragment`, measures non-negative
  durations, guards recording against throwing into app HTTP calls, omits `responseStatus` on failure,
  and ignores `Content-Length` on `HEAD` and `304`. Needs a follow-up when only one body size is known,
  where the hooks send that size alone (V30), for URL schemes and WebSockets, where no hook checks the
  scheme so non-`http`/`https` URLs that the client refuses are recorded as failed requests and
  `WebSocket.connect` under `PostHogHttpOverrides` is recorded with status 101 (V32), for opt-out or
  explicit `stopSessionRecording()` at the start and requests running across `reset()`, `optOut()`,
  `close()` or `stopSessionRecording()`, which none of the hooks drops (V33), and for
  `PostHogHttpOverrides` installed together with `PostHogHttpClient` or `dio.addPostHog()`, which
  records a request twice (V34). PostHog/posthog-android#1092 (`038fefd99`) shipped in
  `android-v4.4.1` (`core-v7.4.11`), before #1089 (`f1257bd62`) and #1090 (`514df088b`) in
  `android-v4.4.2` (`core-v7.4.12`), so only Flutter Android builds resolving `4.4.0` within
  `[4.4.0,5.0.0)` inherit V1 to V3 and V13 (in `design.md`) until they resolve `4.4.1` or newer.
- **posthog-kmp:** at `1099925`, `SessionReplayConfig.captureNetworkTelemetry` defaults to `true` in
  `posthog-kmp/src/commonMain/kotlin/com/posthog/kmp/PostHogConfig.kt` and forwards on iOS to
  `posthog-ios` (`posthog-kmp/src/iosMain/kotlin/com/posthog/kmp/PlatformCapture.ios.kt`). On Android
  at `1099925`, `posthog-kmp` ignores `captureNetworkTelemetry` and does not capture network timing:
  `posthog-kmp/src/androidMain/kotlin/com/posthog/kmp/PostHog.android.kt` initializes a private
  `internal` `PostHogAndroid.with` instance stored in
  `posthog-kmp/src/jvmCommonMain/kotlin/com/posthog/kmp/PostHog.jvmCommon.kt`,
  `posthog-kmp/build.gradle.kts` declares `posthog-core` and `posthog-android` as `implementation` (not
  `api`), and `androidMain` exposes neither `postHogInstance` nor an OkHttp interceptor factory, so an
  app-installed `PostHogOkHttpInterceptor()` targets the uninitialized global `PostHog` singleton.
  `gradle/libs.versions.toml` pins `posthog-ios` `4.2.0` (predating `4.5.2` / PostHog/posthog-ios#1187
  and `4.5.7`) and `posthog-android` `4.2.3` (predating `android-v4.4.1` and `android-v4.4.2`), so KMP
  apps get the behavior of those pinned native versions.
  On iOS, `reset()`, `optOut()` and `close()` forward directly to `PostHogSDK.shared` in
  `posthog-kmp/src/appleMain/kotlin/com/posthog/kmp/PostHog.apple.kt`, so `posthog-kmp` tracks its
  pinned `posthog-ios` version without React Native-style wrapper gaps (V12, V24, V28). Its browser JS
  and Wasm targets (`posthog-kmp/src/jsMain/kotlin/com/posthog/kmp/PostHog.js.kt` and
  `posthog-kmp/src/wasmJsMain/kotlin/com/posthog/kmp/PostHog.wasmJs.kt`) wrap `posthog-js` and are out
  of scope.
- **posthog-react-native:** its option is iOS only and posthog-ios records the requests, so it follows
  posthog-ios. Its items have no `duration`, because React Native sends its requests on ios without a
  completion handler (V11). It reads the cached remote value once, when it sets up the native SDK (V12). A
  request that was running at `reset()`, or that completed before it and is not recorded yet, is recorded in
  the old session when the SDK records it after replay is active again and before JavaScript reads the
  session again (V24). `shutdown()` does not stop the native SDK, so a request that is running then is still
  recorded (V28).
- **posthog-js:** not affected. The browser shape stays as it is.
- **Replay player (PostHog/posthog):** no change is needed to show an item. It already reads these fields,
  and it shows "No response" for an item with a method and no status
  (`frontend/src/scenes/session-recordings/apm/playerInspector/ItemPerformanceEvent.tsx:120-135` at
  `91bf421c3`). It needs a change before it can show a mobile cache hit: today it shows no size for
  `transferSize: 0` (decision 5 in `design.md`).
- **Replay Vision (PostHog/posthog):** needs a follow-up. It keeps a request only when the status is 400
  or more, the status is 0, or the duration is 1000 ms or more
  (`products/replay_vision/backend/temporal/network_capture.py:55,124,296` at `91bf421c3`). So it
  drops a failed request that ends fast and has no status. The follow-up there: treat an item with a
  method and no status as a failed request.
