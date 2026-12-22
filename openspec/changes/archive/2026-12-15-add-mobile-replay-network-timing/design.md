## Context

Three mobile SDKs measure the app's requests for session replay today: posthog-ios, posthog-android
and posthog-flutter. None was written against a spec. This change writes down the shared contract and
lists where they differ. posthog-unity also sends `rrweb/network@1` items, but only with values that
the app passes in, so it is out of scope (decision 14).

References were read at these commits, after an initial fetch on 2026-12-15 and a refresh of
`sdk-specs`, `posthog-android` and `posthog-flutter` on 2026-12-22:

| Repository | Ref | Commit | Fetched |
| --- | --- | --- | --- |
| sdk-specs (base of this branch) | `origin/main` | `fd4ecaa9` | 2026-12-22 |
| posthog-ios | `origin/main` | `bbdafdaad` | 2026-12-15 |
| posthog-android | `origin/main` | `08300a34e` | 2026-12-22 |
| posthog-js | `origin/main` | `a2666eb79` | 2026-12-15 |
| posthog-unity | `origin/main` | `c6b7a6ab6` | 2026-12-15 |
| posthog-flutter | `origin/main` | `43b46e886` | 2026-12-22 |
| PostHog/posthog | `origin/master` | `91bf421c3` | 2026-12-15 |

The reference tests were read, not run.

**Why the native SDKs are the reference.** posthog-js is normally the reference for SDK behavior. For
the wire shape it cannot be: it records the browser's `PerformanceResourceTiming` entry, with fields
that a mobile HTTP client does not have, and it calls the status `status`, not `responseStatus`
(`packages/browser-common/src/replay/network-plugin.ts:495-553`). The replay player already reads the
mobile shape. posthog-js is still the reference for how the remote value is read (decision 2) and for
the filter on own uploads (decision 7).

## Goals / Non-Goals

**Goals:** one contract for timing records that ios, android and flutter can all meet; every known
difference listed; a base that a later headers and bodies change can build on.

**Non-Goals:** headers, bodies and masking; which HTTP clients an SDK hooks, and how; option names
and public API shapes; tracing headers; browser capture.

## Decisions

Decisions 1 to 19 were made on 2026-12-15; decision 20, fragment removal in decision 6 and SDK status
notes reflect the 2026-12-22 refresh.

1. **Gates combine with AND.** posthog-js lets an explicit client value win over the remote value
   (`lazy-loaded-session-recorder.ts:765-788`). Both native SDKs need local and remote on. The spec
   keeps the mobile rule, so a project can turn capture off remotely. Decision 10 is the exception.
2. **Missing or not loaded means off.** posthog-ios, posthog-android (since
   PostHog/posthog-android#1092, `038fefd99`) and posthog-js all do this. The restrictive reading wins,
   because an app that the project turned off must not record for the first seconds of a launch. A
   config from the disk cache counts as loaded, including a cached off value across launches.
3. **The duration end depends on the hook.** The complete response is the better number and matches
   posthog-js (`responseEnd`). An OkHttp interceptor and Flutter's three hooks (`posthog_dio`
   `HttpClientAdapter`, `PostHogHttpClient` and `PostHogHttpOverrides`) end when the response headers
   arrive, so the spec allows that end and asks each SDK to document it. The SDK is not asked to wrap
   the response body.
4. **Failed requests are recorded.** They are often the reason someone opens the replay. The status is left
   out, because any number would be made up. The status of a redirect that the client followed is not the
   status of the request, so it is left out too.
5. **`transferSize: 0` is reserved for a cache hit.** Both native SDKs have a comment that the UI treats
   `0` this way, but the replay player does not. It shows no size for `0`, and labels an item as cached
   only when `decodedBodySize` is also greater than 0 or a response body is present (PostHog/posthog
   `performance-event-utils.ts:372-398`, `:429`, `ItemPerformanceEvent.tsx:518-521`). The meaning stays
   reserved, so that a later player change can use it. posthog-android can send `0` because OkHttp reports
   cache hits. An SDK with no cache signal leaves the field out.
6. **The user name, the password and the fragment are removed from the URL.** Credentials and fragments
   have no place in timing records: HTTP never sends the fragment to the server, browser
   `PerformanceResourceTiming.name` excludes fragments per the Fetch standard ("finalize and report
   timing"), and a fragment can hold client-side state or tokens. posthog-flutter implements both
   credential removal (`posthog_flutter/lib/src/posthog_flutter_io.dart:1356`, `:1368-1369`) and fragment
   removal (`posthog_dio/lib/src/posthog_dio_adapter.dart:148`,
   `posthog_http/lib/src/posthog_http_client.dart:49`,
   `posthog_http/lib/src/posthog_http_overrides.dart:116`, `:315`, `:400`), while posthog-ios and
   posthog-android still need a change for credentials (V23) and fragments (V31). posthog-js does not
   remove credentials either (the browser already omits fragments from `PerformanceResourceTiming`), and
   the manual API of posthog-unity is out of scope. The query string is kept by default. An SDK may offer
   an option that redacts query values.
7. **The own-upload filter depends on the hook.** posthog-ios hooks all of `URLSession`, its own uploads
   included, so it must filter or it records its own traffic without end. posthog-js always filters for
   the same reason. So the rule is a SHALL NOT for uploads that go through the hook. A hook that the app
   installs on its own client does not see SDK uploads, unless the app gives that client to the SDK (V16).
   The host test compares scheme, host name and port, as posthog-ios does, so a local app server on another
   port of `localhost` is not the PostHog host.
8. **Start or end are both allowed for the event timestamp and the session.** The two native SDKs differ,
   and the item's own `timestamp` is always the start, so the player can place the request. For the session,
   this covers a change that does not come from `reset()`, `optOut()` or `close()` (decision 18). When the
   session changed while the request ran, an SDK that uses the session at completion should stamp the event
   with the end. With the start, the event is earlier than its session. posthog-android already uses the end
   (`OkHttp:101`). posthog-flutter attaches the session at completion and uses the end on Android
   (`SnapshotSender.kt:98`) and the start on iOS (`PosthogFlutterPlugin.swift:1391-1398`).
9. **One request per event or a batch are both allowed.** Both native SDKs put one request in an event,
   and send it with the touches that are waiting.
10. **The ios manual wrappers stay outside the gates.** `postHogData`, `postHogUpload` and
    `postHogDownload` keep checking only that replay is active (V9). Turning network timing off in the
    project does not stop them. The opt-out rule of decision 17 still applies to them (V21).
11. **A request whose end is not visible can be late or missing.** This accepts what posthog-ios does for
    a task without a completion handler (V11). An SDK whose hook sees the error, such as an OkHttp
    interceptor, does not get this exception. The gates cannot be checked at an end that is not visible, so
    a late request is dropped when a gate was closed at any time since its start.
12. **The extra android differences stay divergences.** Redirect times (V5), cache-hit times (V6) and
    the size after a rejected cached copy (second part of V7) are for a later posthog-android
    follow-up. The spec keeps the rule and is not loosened for them.
13. **A pause in the background is optional.** posthog-ios has one and posthog-android does not.
14. **A manual call with the app's own values is out of scope.** posthog-unity has no hook and no wrapper.
    The app calls `RecordNetworkRequest` after each request and passes the URL, the status, the duration
    and the size (`com.posthog.unity/Runtime/PostHogSDK.cs:1103`,
    `com.posthog.unity/Runtime/SessionReplay/NetworkTelemetry.cs:64-105`). The SDK does not see the
    request, so it cannot follow rules about its start, its end or its size. Direct app calls to
    `Posthog().captureNetworkRequest` in posthog-flutter (`posthog_flutter/lib/src/posthog.dart:1430`)
    with app-measured times and sizes are likewise out of scope for how those values are measured
    (though the method checks the gates and strips credentials), while Flutter's `posthog_dio` and
    `posthog_http` hooks are in scope. The posthog-ios wrappers stay in scope too, because the SDK
    sends and measures the request itself.
15. **The start is before the connection setup.** posthog-ios takes it when the task is created, and a
    slow connection is a main reason to look at the timing. OkHttp's `sentRequestAtMillis` is later, so
    posthog-android needs a change (V14). An OkHttp interceptor runs after the wait in OkHttp's own queue,
    so the spec does not require that wait.
16. **`reset()` keeps the remote value.** `capturePerformance` is project config, like the replay masking in
    `session-replay-privacy`. posthog-ios, posthog-android (since PostHog/posthog-android#1092) and
    posthog-js all keep it.
17. **A request that starts while the user is opted out is never recorded.** This also holds when the user
    opts in before the request completes, because the app sent the request without consent to record it. An
    SDK does not know the opt-out state before `setup()`, and it can need longer to read the stored value, for
    example on Android before the first unlock of the device. If the user is opted out when the SDK has
    resolved the state, a request that started before that counts as started while opted out. The state comes
    from the stored value, or from the configured start state when no value is stored or when a wrapper keeps
    the value itself. If the user is not opted out then, the SDK may record the request. This is decided for
    this spec, not taken from posthog-js. posthog-js records requests that completed before replay started, as
    initial entries (`packages/browser-common/src/replay/network-plugin.ts:98-109`, `network-config.ts:377` at
    `a2666eb79`). Browser SDKs are out of scope, so that is a difference and not a divergence. The check of
    the other gates at the start stays optional. posthog-ios meets the rule in its `URLSession` hook, because
    the hook is not installed while the user is opted out. posthog-android (V20) and posthog-flutter's hooks
    (V33) do not meet it yet, and the posthog-ios manual wrappers miss one case (V21).
18. **A request that started before `reset()`, `optOut()` or `close()` and is not recorded yet is never
    recorded, in any session.** After `reset()` the next session can belong to another user, and that user's
    recording must not show the requests of the first one. After `optOut()` the consent is gone. After
    `close()` the next `setup()` can use another project, and that project must not get the requests of the
    first one. The old session does not get the request either, because the call ended that recording. The
    rule also covers a request that completed before the call but is recorded late, and one that waits in a
    batch. A request is recorded once the event that holds it is captured, and that event is still delivered.
    The exception is an event in a replay buffer that the SDK still holds back: the SDK may discard it. Both
    native SDKs discard it at the next recording start or session (posthog-ios
    `PostHogReplayIntegration.swift:376-378`, `:704-713`, posthog-android `PostHogReplayIntegration.kt:1371`,
    `:4351-4359`). This is decided for this spec, not taken from posthog-js. The difference in decision 17
    applies to `reset()` and `optOut()` too. posthog-ios meets the rule in its `URLSession` hook, for
    `close()` because it stops the hook. Its manual wrappers meet it for `reset()` and `close()`, but miss one
    case for `optOut()` (V21). Under React Native on ios, a request that was running at `reset()`, or that
    completed before it and is not recorded yet, is recorded in the old session when the SDK records it after
    replay is active again and before JavaScript reads the session again (V24). There `shutdown()`, the React
    Native name of `close()`, does not stop the native SDK (V28). posthog-android (V22) and posthog-flutter's
    hooks (V33) do not meet the rule yet.
19. **Only `http` and `https` requests are recorded, and no WebSocket connection.** `URLSession` also loads
    `data:` and `file:` URLs. A `data:` URL is the content itself, and a `file:` URL is a local path. The rule
    matches posthog-js when it records only the timing: it then reads the browser's performance entries
    (`packages/browser-common/src/replay/network-plugin.ts:98-109`, `:149-178` at `a2666eb79`), and the Fetch
    standard reports the timing only for an HTTP(S) scheme (https://fetch.spec.whatwg.org/, "fetch response
    handover"). OkHttp refuses another scheme, posthog-ios records it (V27), and posthog-flutter records a
    scheme that the Dart client refuses as a failed request (V32). A WebSocket connection is a long-lived
    channel, not a request with a duration, and its URL can hold a token. posthog-js records none: it has no
    hook for one, and a browser reports no timing for it. OkHttp changes `ws:` and `wss:` to `http:` and
    `https:` before the interceptor runs, so a check of the scheme does not find it there, and posthog-android
    records it (V29). Dart's `WebSocket.connect` does the same through `HttpClient`, so posthog-flutter
    records it under `PostHogHttpOverrides` (V32).
20. **Timing capture fails open.** Timing capture observes app HTTP requests and must never break them,
    like `tracing-headers` for header injection. If reading a body size throws (such as OkHttp's
    `RequestBody.contentLength()`), the SDK omits `transferSize` or drops the item and returns the
    response unchanged; if recording fails, it drops the item and preserves the response or the request's
    own error. posthog-flutter wraps recording in `try`/`catch` with tests, posthog-ios records
    asynchronously on its internal queue without throwing into callers, and posthog-android `08300a34e`
    needs a follow-up (V35).

## Requirement, reference and test map

Path shorthands:

- `NetPlugin` = `PostHog/Replay/Plugins/Network/PostHogSessionReplayNetworkPlugin.swift`
- `Interceptor` = `PostHog/Replay/Plugins/Network/URLSessionInterceptor.swift`
- `OkHttp` = `posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt`
- `RemoteConfig` = `posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt`
- `ReplayIntegration` = `posthog-android/src/main/java/com/posthog/android/replay/PostHogReplayIntegration.kt`

| Requirement | posthog-ios `bbdafdaad` | posthog-android `08300a34e` | Covering test |
| --- | --- | --- | --- |
| Network timing wire format | `PostHog/Replay/NetworkSample.swift:28-46`, `NetPlugin:197-207`, `PostHog/Replay/PostHogReplayIntegration.swift:1123-1131` | `OkHttp:87-101`, `ReplayIntegration:1225-1234` | ios `NetworkSampleTest.swift:29-52`, `:74-91`; android plugin name only, `PostHogOkHttpInterceptorTest.kt:188-216`; flutter (`43b46e886`) covers wire format |
| Capture gates | `NetPlugin:182-185`, `Interceptor:39-42`, `:78-80`, `:140-143`; opt-out `PostHog/PostHogSDK.swift:330-337`, `:397-401`, `:3907`; a late record, a change of the local option and the manual wrappers diverge (V17, V18, V21) | `OkHttp:66-68`; opt-out at the start diverges (V20) | ios plugin start and stop only, `PostHogSessionReplayManualModeTest.swift:398-410`, `:451-498`; android `PostHogOkHttpInterceptorTest.kt:250-314` (remote config not loaded, before setup); flutter (`43b46e886`) hooks diverge on opt-out at the start (V33). **None** for the opt-out rule |
| Remote network timing value | `NetPlugin:76-94`; the number `1` diverges (V19) | `OkHttp:33-38`, `RemoteConfig:179-180`, `:781-801`, `:933-1144`, `:2142-2153`, `posthog/src/main/java/com/posthog/PostHog.kt:3074` | ios `PostHogSessionReplayPluginTest.swift:60-145`, `PostHogRemoteConfigTest.swift:1148-1164` (`reset()`); android `PostHogOkHttpInterceptorTest.kt:250-276`, `PostHogRemoteConfigTest.kt:1732-1969`, `:2046-2114`, `PostHogSharedPreferencesTests.kt:126-301`; js `lazy-sessionrecording.test.ts:822-854` |
| Request start and duration | `Interceptor:52-63`, `:117-120`; requests that overlap diverge (V15) | start diverges, `OkHttp:72-73`, `:92-93` | **None** in native SDKs |
| Requests without a response | `Interceptor:77-98`, `:109-113`; a failure after the headers diverges (V8, V26) | diverges, `OkHttp:40-48` | **None** in native SDKs for a failed request (covered in flutter at `43b46e886`); ios `NetworkSampleTest.swift:74-91` for the omitted field; a run with a `URLSession` data task on macOS 27.2.1 (not on ios): after a followed redirect, a refused connection (-1004), a dropped connection (-1005), too many redirects (-1007) and a bad `Location` give the task no response |
| Transfer size | `Interceptor:122-126`; an unknown size and `HEAD` diverge (V8) | `OkHttp:74-85`; an unknown size and an empty response diverge (V7, V8) | **None** in native SDKs; flutter (`43b46e886`) covers `HEAD` and `304`, and diverges when one body size is unknown (V30) |
| Recorded URL: query, redirect | `Interceptor:44-63`, `:109-113`; the manual wrappers diverge (V10) | `OkHttp:41-45`, `:69-71` | **None** in native SDKs |
| Recorded URL: scheme and WebSocket | diverges (V27), `Interceptor:62`, `NetPlugin:99` | scheme: conforms, OkHttp refuses another one; WebSocket: diverges (V29), `OkHttp:61-71` | **None**; ios `PostHogReplayCaptureTouchesTest.swift:728` expects an item for a `data:` URL; flutter (`43b46e886`) diverges on rejected schemes and `WebSocket.connect` under `PostHogHttpOverrides` (V32) |
| Recorded URL: user name, password and fragment | diverges (V23, V31), `Interceptor:44-63` | diverges (V23, V31), `OkHttp:69` | **None** in native SDKs; implemented and tested in flutter (`43b46e886`, `posthog_flutter/lib/src/posthog_flutter_io.dart:1356`, `:1368-1369`; fragment tests at `posthog_dio_adapter_test.dart:211-220`, `posthog_http_client_test.dart:112-126`, `posthog_http_overrides_test.dart:627-639`) |
| Own ingestion requests | `NetPlugin:96-111`, `:187-195`; a path outside the host's path prefix diverges (V25) | no filter (V16) | ios `PostHogSessionReplayPluginTest.swift:147-237`; js `extensions/replay/config.test.ts:204-213` (path only) |
| Delivery and session | `Interceptor:52-63`, `PostHog/Replay/PostHogReplayIntegration.swift:994-1000`, a waiting batch `:1084-1091`, `:1121-1122`; `reset()` `PostHog/PostHogSDK.swift:1114` (diverges under React Native, V24), `optOut()` `:3907`, `close()` `:3991`, `:3997` (not called by React Native, V28) | `ReplayIntegration:1101-1140`, a waiting batch `:1208-1214`; `reset()`, `optOut()` and `close()` diverge (V22) | ios `PostHogReplayCaptureTouchesTest.swift:719-735` (manual wrapper), `:657-683` (a waiting batch, touches only); android `PostHogReplayIntegrationTest.kt:1664-1675`, `:1413-1431` and `:1778-1794` (a waiting batch, touches only); flutter (`43b46e886`) diverges on `reset()`, `optOut()`, `close()` and combined hooks (V33, V34). **None** for a session change, `reset()`, `optOut()` or `close()`, or for two hooks |
| Timing capture fails open | `Interceptor:58-70`, `:84-97`, `:123`, `URLSessionSwizzler.swift:376-381`, `URLSessionExtension.swift:29-49`, `:254` | diverges (V35), `OkHttp:43-47`, `:74` | flutter `capture_network_request_test.dart:143-160`, `:211-223`, `posthog_dio_adapter_test.dart:347-369`, `posthog_http_client_test.dart:166-192`, `posthog_http_overrides_test.dart:729-773`. **None** in native SDKs |

## Duration end for each SDK

| SDK and hook | End |
| --- | --- |
| posthog-ios, task with a completion handler | Complete response (`URLSessionSwizzler.swift:374-384`). Can be omitted when requests overlap (V15) |
| posthog-ios, task without a completion handler | Not known, `duration` omitted (`Interceptor:150-162`) |
| posthog-ios, manual wrappers | Complete response (`URLSessionExtension.swift:21-50`) |
| posthog-android, OkHttp interceptor | Response headers (`OkHttp:73`) |
| posthog-js | Complete response (`network-plugin.ts:522`) |
| posthog-flutter, `posthog_dio` (`dio.addPostHog()`) | Response headers (`posthog_dio/lib/src/posthog_dio_adapter.dart:20`, `:76`) |
| posthog-flutter, `PostHogHttpClient` and `PostHogHttpOverrides` | Response headers (`posthog_http/lib/src/posthog_http_client.dart:7`, `:32`, `posthog_http/lib/src/posthog_http_overrides.dart:372-386`) |

## Known divergences

Needs a follow-up in the SDK:

| # | SDK | Behavior today | Requirement |
| --- | --- | --- | --- |
| V4 | android | Does not record a failed request (`OkHttp:40-48`) | Requests without a response |
| V5 | android | After a redirect, start and duration are those of the last hop (`OkHttp:72-73`) | Request start and duration |
| V6 | android | On a cache hit with no network call, start and end are those of the earlier request that filled the cache. This is the documented behavior of OkHttp's `sentRequestAtMillis` and `receivedResponseAtMillis` (`CacheInterceptor.kt:78-85`, `Response.kt:338-339` at OkHttp 4.12.1). The event timestamp is that end (`OkHttp:101`), so the record can fall before the recording. PostHog drops the whole replay message when an event is 7 or more days off (PostHog/posthog `nodejs/src/ingestion/pipelines/sessionreplay/parse-message-step.ts:22`, `:303-306` at `91bf421c3`) | Request start and duration |
| V7 | android | Sends `transferSize: 0` for an empty response that is not a cache hit (`OkHttp:82-85`), and for a full 200 response after the server rejected the cached copy. The check is `cacheResponse != null` (`OkHttp:78-81`), and OkHttp sets that field for every conditional request (`CacheInterceptor.kt:128-131` at OkHttp 4.12.1, the version that posthog-android builds with) | Transfer size |
| V8 | ios, android | Adds an unknown length as -1 and sends the sum. Both: a 100-byte request body with a response of unknown length gives 99 (`Interceptor:122-126`, `OkHttp:74-85`; the ios manual wrappers at `URLSessionExtension.swift:263-266`). android: a request body of unknown length with a 2,048-byte response gives 2047. ios: a failed request with a 100-byte body gives 100, a request that fails after the headers counts the announced response length (`Interceptor:109-126`), a response to a `HEAD` request counts as its `Content-Length` although it has no body, and a body sent as a stream or through an upload task counts as 0, because only `httpBody` is read | Transfer size |
| V10 | ios | The manual wrappers that take a URL or resume data do not pass on the request (`URLSessionExtension.swift:72-74`, `:136-142`, `:208-214`, `:225-231`), so `name` comes from the response (`:257`). After a redirect it is the final URL, which can be a signed URL with a credential in its query string. When the request fails, `name` is empty | Recorded URL |
| V12 | react-native | Combines its local option with the cached remote value once, when it sets up the native SDK, and passes the result to it as the local option (`packages/react-native/src/posthog-rn.ts:4777-4793`, `:4963` at posthog-js `a2666eb79`). When replay stops and starts again, it does not read the value again (`:4716-4741`). If the cached value was off at that setup, capture stays off until the native SDK is set up again, normally at the next app launch, even when a new remote config turns the value on | Capture gates |
| V14 | android | Takes the start from OkHttp's `sentRequestAtMillis` (`OkHttp:72`). OkHttp sets it in its last interceptor, after the connection setup (`CallServerInterceptor.kt:35`, `RealCall.kt:176-186` at OkHttp 4.12.1). The start is late, and the duration is too short by the setup time | Request start and duration |
| V15 | ios | When requests overlap, `finishAll()` can record a completed task before its completion handler runs (`Interceptor:69`, `:96`, `:150-162`). The handler then finds no stored sample (`:90-92`), so the item has no `duration` although the end is visible. Follow-up: `finishAll()` skips a task that has a wrapped completion handler | Request start and duration |
| V16 | android | Has no filter for its own uploads. Its interceptor sits on a client that the app owns, so it normally does not see them. But an app can set the internal option `PostHogConfig.httpClient` (`@PostHogInternal`, `posthog/src/main/java/com/posthog/PostHogConfig.kt:406-407`) to a client with the interceptor. The SDK then uploads through the hook (`posthog/src/main/java/com/posthog/internal/PostHogApi.kt:86-87`), and it records its own uploads | Own ingestion requests |
| V17 | ios | When a gate is closed at completion and the plugin was not stopped, the stored sample stays (`Interceptor:78-80`). After the gates open again, the next request that starts or completes makes the SDK record the old one, without `duration` (`:150-162`). This late path checks the gates when it records (`:140-143`), not when the request ended. So a request that ended while a gate was closed is recorded after the gate opens. When the hook does not see its end, this breaks the rule for late records. Follow-up: remove the sample before the gate check, and when a gate closes, drop the samples of the tasks whose end the hook does not see | Capture gates |
| V18 | ios | A remote config load does not stop an installed plugin whose type the local options no longer allow (`PostHogReplayIntegration.swift:2577-2592`, `PostHogSessionReplayConfig.swift:161-163`), and the plugin's gate does not read the remote value (`NetPlugin:182-185`). Local option off, then remote value off, then local option on: the SDK records while the remote value is off, until the next config load or until recording restarts. The opposite case: the SDK installs its plugins when recording starts (`PostHogReplayIntegration.swift:424-437`) or when a config loads (`:2577-2597`). So an option that is off at the start of a recording, and that the app turns on while replay records, has no effect until the next config load or the next recording start | Capture gates |
| V19 | ios | Reads `capturePerformance` and `network_timing` with `as? Bool` (`NetPlugin:83`, `:87-88`), which also accepts the JSON number `1`. So `1` counts as on. The server sends booleans, so no project sees this yet | Remote network timing value |
| V20 | android | Checks the gates only after the response (`OkHttp:66-68`) and does not read the opt-out state before the request (`OkHttp:40-48`). A request that starts while the user is opted out is recorded when `optIn()` starts replay before it completes. The same holds for a request that started before `setup()`, when the user was opted out at `setup()` and opts in before the request completes. Follow-up: read the opt-out state before `chain.proceed`, and at `setup()` for the requests that started before it | Capture gates |
| V21 | ios | The manual wrappers do not read the opt-out state (`URLSessionExtension.swift:21-50`, `:247-251`). Normally the record is dropped, because `optIn()` starts a new session (`PostHogSDK.swift:3840-3842`). When the app did not want replay at the opt-out, the session stays the same. If the app then calls `startSessionRecording()` before the request completes (`:4078-4080`), the wrapper records it. The same holds for a request that was running at `optOut()`. Follow-up: read the opt-out state when the wrapper starts, and drop the record when `optOut()` was called since | Capture gates, Delivery and session |
| V22 | android | Reads the session when it buffers the record (`ReplayIntegration:1126-1140`), and the event gets the distinct id that is current then (`:1225-1234`). The fallback path does the same (`posthog/src/main/java/com/posthog/internal/replay/RRUtils.kt:20-33`). Now that PostHog/posthog-android#1092 keeps the remote value on across `reset()`, a request of user A that completes after `reset()` is recorded under user B as soon as replay is active for user B. A request that was running at `optOut()` is recorded after `optIn()`. `close()` does not mark the running requests (`posthog/src/main/java/com/posthog/PostHog.kt:803-847`), so a request that runs across `close()` and a `setup()` with another project is recorded in that project. Follow-up: read at the start a counter that `reset()`, `optOut()` and `close()` raise, and drop the record when it changed | Delivery and session |
| V23 | ios, android | Record the URL with its user name and password (`Interceptor:44-63`, the ios manual wrappers at `URLSessionExtension.swift:257`, `OkHttp:69`) | Recorded URL |
| V24 | react-native, on ios | The JavaScript layer owns the session, so the native `reset()` starts no new one (`PostHog/PostHogSessionManager.swift:78-81`, `:179-180`). The native SDK gets the new id at the next session read in JavaScript (`packages/react-native/src/posthog-rn.ts:3362-3376` at posthog-js `a2666eb79`), normally with the next event. `reset()` also stops replay until the next flags response (`PostHog/PostHogRemoteConfig.swift:1434-1458`). A request that was running at `reset()`, or that completed before it and is not recorded yet, is recorded in the old session when the SDK records it after that response and before that read. It is never recorded in the new one. Found by reading the code, not by a test. Follow-up: send the new session id to the native SDK in `reset()` | Delivery and session |
| V25 | ios | When the PostHog host has a path prefix and the request path does not start with it, the own-upload filter compares the whole path (`NetPlugin:134-141`, `:103-110`). With the host `https://proxy.example.com/ph`, an app request to `https://proxy.example.com/batch` is not recorded. The same holds for `/e/`, `/i/` and the snapshot endpoint. Follow-up: when the host has a prefix, match only a path that starts with it | Own ingestion requests |
| V26 | ios | When a request fails after the response headers arrived, the manual wrappers pass no response to the record (`URLSessionExtension.swift:40-47`). So the item has no `responseStatus`. The `URLSession` hook keeps it (`Interceptor:109-113`) | Requests without a response |
| V27 | ios | Records a request with any scheme. The `URLSession` hook stores the URL without a check (`Interceptor:62`), and its URL filter skips only requests to the PostHog host (`NetPlugin:99`). The manual wrappers do the same (`URLSessionExtension.swift:257`). So a `data:` URL puts its content into `name`, and a `file:` URL puts a local path there. Follow-up: skip a URL that is not `http` or `https`, and move the test at `PostHogReplayCaptureTouchesTest.swift:728` from a `data:` URL to an `http` URL | Recorded URL |
| V28 | react-native, on ios | `shutdown()` is the React Native name of `close()`, and it does not stop the native SDK. `_shutdown()` makes no native call (`packages/react-native/src/posthog-rn.ts:1149-1206` at posthog-js `a2666eb79`). The ios plugin forwards `reset()` (`packages/react-native-plugin/ios/PosthogReactNativePlugin.swift:628`) and the opt-out state (`:657`), but it has no close. So a request that was running at `shutdown()` is still recorded. Found by reading the code, not by a test. Follow-up: close the native SDK in `shutdown()` | Delivery and session |
| V29 | android | Records a WebSocket connection. OkHttp changes its `ws:` or `wss:` URL to `http:` or `https:` (`okhttp3/Request.kt:173-184` at OkHttp 4.12.1) and runs the interceptors of the app for the upgrade (`okhttp3/internal/connection/RealCall.kt:178`). The interceptor does not look for an upgrade (`OkHttp:61-71`), so the item gets the whole URL and the status 101. The OkHttp part was checked with a test interceptor on the JVM. Follow-up: skip a request with the header `Upgrade: websocket` | Recorded URL |
| V30 | flutter | When one body size is known and the other is unknown (`null` or `-1`), all three hooks count the unknown side as `0` and send the known size alone (`posthog_dio/lib/src/posthog_dio_adapter.dart:162-163`, `posthog_http/lib/src/posthog_http_client.dart:66-67`, `posthog_http/lib/src/posthog_http_overrides.dart:413-414`) | Transfer size |
| V31 | ios, android | Record the URL with its fragment (`Interceptor:44-63`, the ios manual wrappers at `URLSessionExtension.swift:257`, `OkHttp:69`) | Recorded URL |
| V32 | flutter | None of the hooks checks the URL scheme or skips a WebSocket upgrade (`posthog_dio_adapter.dart:54-63`, `:140-156`, `posthog_http_client.dart:27-33`, `posthog_http_overrides.dart:85-110`, `:372-406`). A URL with another scheme that the client refuses is recorded in `catch` as a failed request, and `WebSocket.connect` under `PostHogHttpOverrides.install()` runs an `http` or `https` upgrade through `HttpClient` and is recorded with status 101 | Recorded URL |
| V33 | flutter | None of the hooks reads opt-out at the start or tracks `reset()`, `optOut()` or `close()` while a request runs (`posthog_dio_adapter.dart:48-76`, `posthog_http_client.dart:22-33`, `posthog_http_overrides.dart:85-106`, `:330-346`), and the native plugin checks only `remoteEnabled && isSessionReplayActive()` at completion (`PosthogFlutterPlugin.swift:170-173`, `:1373`, `PosthogFlutterPlugin.kt:568-572`, `:596`) | Capture gates, Delivery and session |
| V34 | flutter | Installing `PostHogHttpOverrides.install()` together with `PostHogHttpClient` or `dio.addPostHog()` (with Dio's default `IOHttpClientAdapter`) records each request twice (`posthog_http/lib/src/posthog_http_overrides.dart:36-39`) | Delivery and session |
| V35 | android | Calls `captureNetworkEvent(request, response)` after `chain.proceed(request)` with no `try`/`catch` (`OkHttp:43-47`) and calls `request.body?.contentLength()` (`:74`), which OkHttp declares `@Throws(IOException::class)`. An exception during size lookup or replay recording propagates to the app after the HTTP call succeeded and leaves the response body open | Timing capture fails open |

V1, V2, V3 and V13 were fixed in PostHog/posthog-android#1092 at `038fefd99`, and V9 and V11 are accepted below.

Allowed by the spec, listed so nobody reports them as bugs:

- V9, ios: the manual wrappers check only that replay is active: no local option, no remote value and no
  own-upload filter. A code comment says that the local option is skipped on purpose
  (`URLSessionExtension.swift:247-251`). The missing opt-out check is not part of this (V21).
- V11, ios: a task without a completion handler is recorded only when another task is created or completes
  after it, and not at all if none does (`Interceptor:69`, `:96`, `:150-162`). The item has no `duration`.
  React Native sends its requests on ios in this way, through a session with a delegate
  (facebook/react-native v0.79.6 `packages/react-native/Libraries/Network/RCTHTTPRequestHandler.mm:97`,
  `:103`, with the end at `:173`). So this is the normal path for posthog-react-native there.
- android sends `transferSize: 0` when the body came from the cache.
- posthog-js keeps `user:password@` in the URL, because its cleaning step does not remove it
  (`network-config.ts:309-310`). Browser SDKs are out of scope.
- android stamps the event with the end, ios with the start, and flutter with the end on Android and the
  start on iOS.
- android and flutter check the gates once, at completion. ios also checks at the start. Only the opt-out
  state is required at the start (V20, V33).
- ios pauses its network plugin while the app is in the background (`NetPlugin:69-73`,
  `PostHogReplayIntegration.swift:445-446`). A request that starts then is not recorded. A request that
  completes then takes the V11 path: recorded later with no `duration`, or not at all. android has no
  such pause.
- posthog-js checks the remote value for truth, not for a boolean
  (`lazy-loaded-session-recorder.ts:171-176`, `:782-783` at `a2666eb79`), so `network_timing: "false"`
  counts as on there. Browser SDKs are out of scope. The spec keeps the strict rule for mobile.
- posthog-js matches its listed upload paths without the host (`network-config.ts:172-182`). Only when the
  app sets `rewriteRequestPath`, it also matches the rewritten endpoints, by protocol, host and path
  (`packages/browser/src/utils/request-router.ts:142-151`, called at `network-config.ts:168-170`). The spec
  follows ios here, because a mobile app can call another host with the same path. When the host has a path
  prefix and the request path does not start with it, posthog-js compares the whole path (`:175-182`), as
  ios does (V25).
- ios uses the session at the request start, android and flutter the one at completion. On ios a request
  that spans a session change is dropped, because the record's session is no longer the current one
  (`PostHogReplayIntegration.swift:994-1000`, `:2523-2525`). Both are allowed, except after `reset()`,
  `optOut()` or `close()` (V22, V33).

## Flutter implementation

PostHog/posthog-flutter#779, #782, #785, #786 and #787 merged after the 2026-12-15 draft and were read
at `origin/main` `43b46e886` (`posthog_flutter`, `posthog_dio` and `posthog_http`). On iOS the plugin
reads the remote value through the getter added in PostHog/posthog-ios#1204 (`4aba3ff32b`). As shipped
at `43b46e886`:

- Three Dart hooks measure requests: `dio.addPostHog()` in `posthog_dio` (wrapping Dio's
  `HttpClientAdapter`) and `PostHogHttpClient` and `PostHogHttpOverrides.install()` in `posthog_http`.
  All three end `duration` when the response headers arrive. Direct app calls to
  `Posthog().captureNetworkRequest` (`posthog_flutter/lib/src/posthog.dart:1430`) pass app-measured
  times and sizes and are out of scope for how those values are measured (decision 14).
- One `$snapshot` for each request, sent through the native SDK, with the session at completion. The
  event timestamp is the end on Android (`SnapshotSender.kt:98`) and the start on iOS
  (`PosthogFlutterPlugin.swift:1391-1398`). With the session at completion, an event on iOS can be
  earlier than its session when the session changed while the request ran (decision 8).
- Gates checked once, at completion. On Android the plugin delegates the remote value to
  `posthog-android`, so apps resolving a `posthog-android` release older than
  PostHog/posthog-android#1092 within `[4.4.0,5.0.0)` inherit V1 to V3 and V13 until `posthog-android`
  ships that fix. None of the hooks reads opt-out at the start or drops requests running across
  `reset()`, `optOut()` or `close()` (V33).
- Failed requests are recorded with `responseStatus` omitted.
- `transferSize` is sent only when greater than 0, and `Content-Length` is ignored on `HEAD` and `304`.
  When one body size is known and the other is unknown (`null` or `-1`), all three hooks count the
  unknown side as `0` and send the known size alone (V30).
- User name, password and fragment are removed from the URL
  (`posthog_flutter/lib/src/posthog_flutter_io.dart:1356`, `:1368-1369`;
  `posthog_dio/lib/src/posthog_dio_adapter.dart:148`;
  `posthog_http/lib/src/posthog_http_client.dart:49`;
  `posthog_http/lib/src/posthog_http_overrides.dart:116`, `:315`, `:400`).
- All three hooks and `Posthog().captureNetworkRequest` wrap recording in `try`/`catch` so telemetry
  errors never fail an app HTTP request.
- None of the hooks checks the URL scheme or skips a WebSocket upgrade. A non-`http`/`https` URL that
  the client refuses is recorded in `catch` as a failed request, and `WebSocket.connect` under
  `PostHogHttpOverrides.install()` runs an `http` or `https` upgrade through `HttpClient` and is
  recorded with status 101 (V32).
- Installing `PostHogHttpOverrides.install()` together with `PostHogHttpClient` or `dio.addPostHog()`
  (with Dio's default `IOHttpClientAdapter`) records each request twice (V34).
- No own-upload filter is needed in Dart, because SDK uploads leave from the native layer and do not
  pass through the Dart hooks.

## Overlap with the mobile headers and bodies draft

A separate draft, `add-mobile-replay-network-headers-bodies`, adds headers and bodies for mobile to
`session-replay-privacy`. It is not committed yet. This change is meant as its base: it creates the
item that the draft adds fields to. Both agree that headers and bodies attach only to a request that
timing already records. They disagree on these points, and the draft should settle them when it
rebases:

| # | Point | This change | The draft |
| --- | --- | --- | --- |
| O1 | Own ingestion requests | SHALL NOT record, but only when SDK uploads go through the hook | SHALL NOT, for every mobile SDK |
| O2 | Local and remote | Both must be on | posthog-js rule for headers and bodies: a local `false` wins, otherwise local `true` or remote `true` (its open decision D1) |
| O3 | When the remote value is read | Current value for each request | At replay start and on each config update |
| O4 | `responseStatus` | Omitted when there is no response | Its wire scenario always has one |
| O5 | URL credentials | The user name and the password SHALL be removed | Not in the draft (its D11). This change covers it, so the draft can drop D11 |
| O6 | Home of the rules | New capability `session-replay-network-timing` | Extends `session-replay-privacy`, with a new capability as the alternative (its D12). The folder now exists |

O2 is not a conflict in itself. Timing and headers or bodies can have different rules, but an app
could then have headers and bodies on and timing off. The draft attaches them only to recorded
requests, so they would not be sent.

## Risks / Trade-offs

- **Few tests back this contract.** Both native SDKs now test `Remote network timing value`, while six
  of the ten requirements still have no test for their main rule in either native SDK. Flutter tests
  cover the wire format, failed requests, `HEAD` and `304` `transferSize`, credential and fragment
  stripping, and fail-open recording. The remaining line references show what the code does, not that a
  test protects it.
- **posthog-android startup behavior changed.** PostHog/posthog-android#1092 (`038fefd99`) made the
  decision 2 change on `main`. On a first launch nothing changes, because replay is not active before a
  config loads. The change affects a launch with a cached replay config and no cached
  `capturePerformance` value. If the project turned network timing on since the last launch, the
  requests before the config arrives are lost. That is the accepted cost of decision 2. If it is off,
  posthog-android no longer records requests at the start of each launch.
- **Durations are not comparable across SDKs.** Decision 3 accepts this and asks for documentation.
- **The query string is recorded by default.** It can hold tokens. This matches posthog-ios, posthog-android
  and posthog-js. Only the manual API of posthog-unity removes it. An SDK can offer an option that redacts
  it, or let the app rewrite the URL or drop the item, as posthog-js does with
  `maskCapturedNetworkRequestFn` (`network-config.ts:312-368`). The mobile API for that belongs to the
  headers and bodies work.
- **Acceptance scenarios are not wired to the test harness yet.**
  `acceptance/private/session-replay-network-timing.feature` carries legacy `@private @client` tags
  without `@sdk:client` until harness adapters can drive a hooked HTTP client.

## Open Questions

None. The last ones were answered on 2026-12-15 (decisions 10 to 19).
