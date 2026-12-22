## Why

posthog-ios, posthog-android and posthog-flutter (added in PostHog/posthog-flutter#779, #782, #785,
#786 and #787) record the network requests of an app in session replay, with timing only: URL,
method, status, start, duration and size. No capability in `openspec/specs/` covers this.
`remote-config` lists `capturePerformance` as "boolean or object" with no rule for reading it, and
`session-replay-privacy` covers browser headers and bodies only.

Without a contract the three SDKs already differ. posthog-android now matches posthog-ios on
`capturePerformance` (PostHog/posthog-android#1092), while the three SDKs still differ elsewhere: a
failed request is recorded on iOS and Flutter and not on Android, `transferSize` and request start
differ across all three, and Flutter's hooks do not drop requests across `optOut()`, `reset()` or
`close()`.

## What Changes

- **New requirement: Network timing wire format.** The `$snapshot` envelope, the `rrweb/network@1`
  plugin event and the eight item fields.
- **New requirement: Capture gates.** Local option AND remote value AND replay active, checked for
  each request, at least at completion. A request that started while the user was opted out is never
  recorded. An SDK that records a request late drops it when a gate closed since its start.
- **New requirement: Remote network timing value.** A boolean is used as is, an object uses
  `network_timing`, and a missing value or a config that is not loaded means off. A cached value, on or off,
  applies after a relaunch, and `reset()` keeps it. Only the remote config endpoint changes it, not a
  feature flags response.
- **New requirement: Request start and duration.** The start is when the app hands the request to the HTTP
  client, or when the hook first sees it, before the connection setup. The end is the complete response
  where the SDK's hook reports it, otherwise the response headers. A cache hit has its own times.
- **New requirement: Requests without a response.** Recorded, with `responseStatus` omitted. When the hook
  sees a request fail after the headers, the item keeps its status and has no `transferSize`. The status of
  a redirect that the client followed does not count.
- **New requirement: Transfer size.** The sum of the two body sizes. Omitted when either size is unknown,
  or when the sum is not greater than 0. Only a response body from the cache can be `0`.
- **New requirement: Recorded URL.** Only `http` and `https` requests are recorded, and no WebSocket
  connection. The original URL with its query string and without its fragment by default, and the final
  status after a redirect. The SDK SHALL remove the user name, password and fragment. It can offer an
  option that redacts query values, or let the app rewrite the URL or drop the item.
- **New requirement: Own ingestion requests.** An SDK whose uploads go through the client that it hooks
  SHALL NOT record them.
- **New requirement: Delivery and session.** One request per event or a batch are both fine. The session is
  the one at the request start or at its completion. A request that started before `reset()`, `optOut()` or
  `close()` and is not recorded yet is never recorded, also when it waits in a batch. A request that two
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
  (V23, V31), the URL
  that the manual wrappers record (V10), the size when one body size is unknown, the request fails or the
  method is `HEAD` (V8), the status in the manual wrappers when a request fails after the headers (V26),
  three cases where the app changes the local option while replay records (V17, V18), a remote value sent as
  the number `1` (V19), one opt-in case in the manual wrappers (V21), app requests to an ingestion path
  outside the path prefix of the PostHog host (V25), and requests with a scheme other than `http` and
  `https` (V27). Two differences are accepted: the manual wrappers skip the local option and the remote
  value (V9), and a task without a completion handler is recorded late or not at all (V11).
- **posthog-android:** PostHog/posthog-android#1092 (`038fefd99`) aligned `capturePerformance`
  reading, `false` cache persistence and `reset()` retention. Needs a follow-up for requests that
  started while the user was opted out, requests that were running at `reset()`, `optOut()` or
  `close()`, failed requests, `transferSize`, the request start (before the connection setup, after a
  redirect and on a cache hit), the user name, password and fragment in a URL, a WebSocket
  connection, its own uploads when the app passes a client with the interceptor, and unguarded timing
  capture and `RequestBody.contentLength()` after `chain.proceed` (V4 to V8, V14, V16, V20, V22, V23,
  V29, V31 and V35).
- **posthog-flutter:** shipped at `43b46e886` (`posthog_flutter`, `posthog_dio` and `posthog_http`).
  It matches on the main path, removes `user:password@` and `#fragment`, guards recording against
  throwing into app HTTP calls, omits `responseStatus` on failure, and ignores `Content-Length` on
  `HEAD` and `304`. Needs a follow-up when only one body size is known, where the hooks send that
  size alone (V30), for URL schemes and WebSockets, where no hook checks the scheme so
  non-`http`/`https` URLs that the client refuses are recorded as failed requests and
  `WebSocket.connect` under `PostHogHttpOverrides` is recorded with status 101 (V32), for opt-out at
  the start and requests running across `reset()`, `optOut()` or `close()`, which none of the hooks
  drops (V33), and for `PostHogHttpOverrides` installed together with `PostHogHttpClient` or
  `dio.addPostHog()`, which records a request twice (V34). Apps on Android that resolve a
  `posthog-android` release older than PostHog/posthog-android#1092 within `[4.4.0,5.0.0)` inherit
  the old Android remote-value behavior until `posthog-android` ships that fix.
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
  (`products/replay_vision/backend/temporal/network_capture.py:55`, `:124`, `:296` at `91bf421c3`). So it
  drops a failed request that ends fast and has no status. The follow-up there: treat an item with a
  method and no status as a failed request.
