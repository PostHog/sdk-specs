# Spec Delta

## MODIFIED Requirements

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
