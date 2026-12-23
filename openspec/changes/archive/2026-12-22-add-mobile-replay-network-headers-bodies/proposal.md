## Why

Mobile session replay records network timing only (see `session-replay-network-timing`).
`posthog-ios`, `posthog-android`, `posthog-flutter`, `posthog-react-native` and `posthog-kmp` send
the URL, method, status, start time, duration and transfer size of a request, and never a header or
a body. Browser replay records both behind an opt-in, with a sensitive-header denylist, a body size
limit, a default body scrubber and a masking callback.

The backend already sends `sessionRecording.networkPayloadCapture` to every SDK
(`posthog/models/remote_config.py` in `PostHog/posthog`), and the replay player already renders
`requestHeaders`, `responseHeaders`, `requestBody` and `responseBody` from a mobile
`rrweb/network@1` event (`frontend/src/scenes/session-recordings/apm/performance-event-utils.ts` and
`frontend/src/scenes/session-recordings/apm/playerInspector/ItemPerformanceEvent.tsx`). What is
missing is the contract: `session-replay-privacy` states the network protections for the browser
only, and it does not state the header denylist, the size limit or the wire keys at all. Without it,
each mobile SDK would choose its own rules for the most sensitive data replay can capture.

## What Changes

- **New requirement: Mobile replay header and body capture is opt-in.** Two independent settings,
  off by default. Each needs both a local option (`captureNetworkHeaders`, `captureNetworkBodies`)
  and the remote `sessionRecording.networkPayloadCapture.recordHeaders` / `recordBody` value to be
  the boolean `true`, checked at request start and re-checked before invoking
  `maskCapturedNetworkRequest` and again after it returns before queueing or emitting the record.
  Session replay must stay continuously active from request start until the record is placed in a
  replay batch (excluding background capture pauses and automatic session rotation while replay
  remains enabled), discarding any partial copy and dropping the entire record if an explicit stop
  was in effect at start or any replay stop occurred at or after request start even if it restarts
  (matching `session-replay-network-timing`, "Capture gates", for explicit `stopSessionRecording()`
  and extending full-record drop to active-to-inactive stops whenever mobile header or body capture
  resolved enabled at start or `maskCapturedNetworkRequest` is supplied), while omitting headers and
  bodies without copying body bytes for that request if replay was inactive at start with no
  explicit stop in effect. Wrapper SDKs (`posthog-react-native`, `posthog-flutter`) mirror
  `replayActive`, `optedOut`, `explicitlyStopped`, monotonic `replayActivationGeneration` (`0`
  before first activation, incremented on each activation, never reset on stop), monotonic
  `stopGeneration` (`0` initially, incremented on every replay stop or `stopSessionRecording()` call
  when not opted out even before activation), process-monotonic `lifecycleGeneration` (`0` on first
  `setup()`, incremented on every `reset()`, `optOut()`, `optIn()`, `close()`, and subsequent
  `setup()`, never reset), and native-owned remote gates pushed from native; transition immediately
  into `known-inactive` on managed `stopSessionRecording()` while holding against stale pre-stop
  pushes (reconciling any no-op/error), invalidate locally on managed `reset()`/`optOut()`/`close()`,
  and sync before managed `startSessionRecording()` resolves; snapshot three mutually exclusive
  start states (`unknown`, `known-inactive`, or `active`), treating `unknown`/`known-inactive` as
  off (dropping `known-inactive` when `explicitlyStopped` is `true`, and dropping `unknown` locally
  when `maskCapturedNetworkRequest` is supplied); forward the start state with all three generation
  tokens (absent/`null` when `unknown`); and re-check synchronously on native before queueing
  `$snapshot` (always dropping on timing/replay/session/opt-out or `reset()`/`optOut()`/`close()`
  failure; `active` drops on `lifecycleGeneration`, `replayActivationGeneration`, or
  `stopGeneration` change and otherwise strips only when the payload toggle is off;
  `known-inactive` drops if `explicitlyStopped` is `true` or `lifecycleGeneration`/`stopGeneration`
  changed and otherwise strips headers/bodies; `unknown` without a callback drops fail-closed when
  `explicitlyStopped` is `true`, `stopGeneration > 0`, or `lifecycleGeneration > 0`, clock-free, and
  otherwise strips headers/bodies). Only attached to requests the
  SDK already records under `session-replay-network-timing` (with `posthog-ios` manual async
  wrappers checking all three timing gates before capturing headers or bodies).
  `networkPayloadCapture` is project-scoped config, ignores `/flags` responses, and survives
  `reset()`.
- **New requirement: Mobile replay redacts sensitive headers.** The `posthog-js` exact-name list
  plus `location` (13 exact names) and substring list plus `appcheck` and `jwt` (15 substrings),
  compared without regard to case, on both request and response headers before any callback (keeping
  `Content-Location` and `X-*-Location` unredacted unless matching a sensitive substring).
- **New requirement: Mobile replay records only bodies it can read without affecting the app.**
  Deterministic precedence matching `posthog-js`'s `XMLHttpRequest` path (omitting absent bodies
  first, whereas browser `fetch` writes the deny marker on a bodyless request to a denied host):
  absent, bodyless (including request or response `Content-Length: 0`), binary (including
  `application/proto`, `+proto`, `application/x-protobuf`, `application/protobuf`,
  `application/x-google-protobuf`, `application/vnd.google.protobuf` and `application/grpc`),
  `text/event-stream`, one-shot/streamed request bodies, and undecoded `Content-Encoding` bodies are
  omitted without copying body bytes or adding a body-capture wrapper; denied hosts get
  `<hostname> is in deny list` without copying; declared `Content-Length > 1,000,000` gets the size
  marker without copying (while permitting existing zero-copy timing wrappers under
  `session-replay-network-timing` on non-bodyless responses, including `text/event-stream`);
  otherwise copied bytes are bounded to 1,000,000 bytes and decoded strictly as text (UTF-8 or
  declared charset, omitting invalid byte sequences and, as a best-effort heuristic for unlabelled
  binary payloads, decoded strings containing ASCII control characters other than `\t`, `\n` and
  `\r`). When copying an eligible response body as the app reads it, the SDK holds record emission (and `duration` end) until the
  body finishes (EOF, client completion, or all uncompressed `Content-Length` bytes read — never
  compressed wire `Content-Length`), is closed/cancelled, or fails with a read error, discards
  partial copies on early close, cancellation or error (omitting both `transferSize` and
  `responseBody`) while forwarding original transport errors unchanged, and emits nothing if an
  eligible response stream is never read or closed. Errors introduced by capture never reach the app.
- **New requirement: Mobile replay bounds the size of a recorded body.** 1,000,000 raw bytes per
  eligible, non-denied body. An over-limit body is replaced by
  `[SessionReplay] Body too large to record (> 1000000 bytes)`, never truncated, and never buffered
  past the limit.
- **New requirement: Mobile replay network masking callback.** `maskCapturedNetworkRequest`,
  required on mobile SDKs that implement header or body capture and optional on timing-only mobile
  SDKs. Mandatory cleaning — including URL credential and `#fragment` removal and own-ingestion
  filtering from `session-replay-network-timing` ("Recorded URL" and "Own ingestion requests"),
  sensitive-header redaction, body eligibility and host-deny rules, and the body size limit — runs
  first and is not reapplied after the callback. Without a callback,
  the default body scrubber checks `posthog-js` payment-card (brand prefixes including Mastercard
  `2221–2720` + Luhn) and US SSN (excluded groups + identifier-neighbor guard) patterns first, and
  otherwise matches the 11 secret keywords without regard to case (preserving host-deny and
  size-limit placeholder markers); a supplied callback replaces the scrubber. Returning null or
  throwing drops the record. Content cleaners are not reapplied after the callback, whereas runtime
  capture and lifecycle gates are checked both before invoking the callback and after it returns
  before queueing or emitting (stripping headers or bodies if only `recordHeaders`/`recordBody`
  turned off; dropping the record if replay stopped or stopped and restarted, timing capture turned
  off, or `optOut()`, `reset()`, or `close()` invalidated it). All rules and the callback run in the layer that captured the
  request, off the app's HTTP request, response delivery, `read()` and `close()` paths (serial SDK
  background queue/executor on multi-threaded native SDKs, later event-loop macrotask on
  single-threaded JS/Dart runtimes, with session attribution and lifecycle snapshot captured on the
  HTTP hook and an in-memory-only bounded pending queue of at most 32 records and 16,000,000 copied
  body bytes, including any record currently executing post-copy steps or
  `maskCapturedNetworkRequest`).
- **New requirement: React Native captures network headers and bodies in JavaScript.** Keyed
  statically on local configuration: whenever local `captureNetworkHeaders` is `true`, local
  `captureNetworkBodies` is `true`, or `maskCapturedNetworkRequest` is supplied, JavaScript owns
  network request capture and turns native network recording off once at `setup()` on both iOS and
  Android, emitting timing-only records while remote toggles are off and attaching headers/bodies
  synchronously when enabled so each request is recorded once without cross-bridge races and the
  callback is never bypassed.
- **New requirement: Mobile replay network records use the browser field names.** `requestHeaders`,
  `responseHeaders`, `requestBody` and `responseBody` on the `rrweb/network@1` request item, with
  lower-case header names and `, `-joined multi-value headers.
- **Modified requirement in `session-replay-network-timing`: Network timing wire format.** Points
  to `session-replay-privacy` when mobile header or body capture is enabled or a network capture
  masking callback is set, and clarifies the timing-only scenario condition.
- **Hand edits at archive** (no requirement changes there):
  `openspec/specs/session-replay-privacy/spec.md` (Public signature block, Behavior items 9 and 10,
  Lifecycle behavior, Concurrency & ordering guarantees, and Interactions),
  `openspec/specs/session-replay-network-timing/spec.md` (Purpose and Interactions),
  `openspec/specs/reset/spec.md` and `openspec/specs/remote-config/spec.md` (naming project-scoped
  network payload capture alongside replay masking as preserved across `reset()`).

URL credential (`user:password@` and `user@`) and `#fragment` stripping and own-ingestion request
filtering are owned by `session-replay-network-timing` ("Recorded URL" and "Own ingestion
requests") and are cross-referenced rather than duplicated here.

Where mobile differs from `posthog-js`, the difference is deliberate and listed in `design.md` (D1
to D15). The requirement "Browser replay network body scrubber replacement" stays browser-scoped.

Out of scope: SDK implementation, the capture mechanism each platform uses, the project settings
support matrix and warning copy in the PostHog app, and SDK docs.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-privacy`: seven added requirements; hand edits to Public signature(s), Behavior
  items 9 and 10, Lifecycle behavior, Concurrency & ordering guarantees, and Interactions at
  archive.
- `session-replay-network-timing`: `Network timing wire format` updated to cross-reference
  `session-replay-privacy`; hand edits to Purpose and Interactions at archive.
- `reset` and `remote-config` (hand edits at archive, no requirement changes): name project-scoped
  network payload capture alongside replay masking as preserved across `reset()`.

## Impact

- **posthog-android:** Read `sessionRecording.networkPayloadCapture`, expose
  `captureNetworkHeaders`, `captureNetworkBodies` and `maskCapturedNetworkRequest` on
  `PostHogSessionReplayConfig` (bridged to `PostHogOkHttpInterceptor`), expose internal getters and
  replay event injection for wrapper SDKs, and capture headers and bounded request/response bodies
  in `PostHogOkHttpInterceptor` (OkHttp only, as today).
- **posthog-ios:** Read `sessionRecording.networkPayloadCapture`, expose `captureNetworkHeaders`,
  `captureNetworkBodies` and `maskCapturedNetworkRequest` on `PostHogSessionReplayConfig`, expose
  SPI getters and replay event injection for wrapper SDKs, capture headers and bodies on
  instrumented `URLSession` completion-handler tasks and manual async helpers, and add an opt-in
  zero-swizzling `PostHogURLSessionDelegate` base class plus forwarding hooks (`didReceive` /
  `didComplete`) for custom `URLSession` delegates and Alamofire `EventMonitor` (with opt-in
  single-class `delegateClass` swizzling as an optional follow-up).
- **posthog-flutter:** Network timing is already shipped (`6.5.0+`, with `posthog_dio` and
  `posthog_http`). Extends Dart `PostHogSessionReplayConfig` and the three Dart capture points
  (`posthog_dio`, `PostHogHttpClient` and `PostHogHttpOverrides`), reading resolved remote
  `networkPayloadCapture` flags from the native SDKs and running all redaction, bounded stream copy,
  size-limit, scrubbing and callback rules in Dart before crossing the method channel.
- **posthog-react-native (in `posthog-js`):** Android network timing
  ([PostHog/posthog-js#6313](https://github.com/PostHog/posthog-js/pull/6313)) is open alongside
  shipped iOS timing. Whenever local `captureNetworkHeaders` is `true`, local `captureNetworkBodies`
  is `true`, or `maskCapturedNetworkRequest` is supplied, turns native network recording off once at
  `setup()` on both iOS and Android and captures in JavaScript by wrapping `XMLHttpRequest` and
  `fetch`, applying all rules and `maskCapturedNetworkRequest` there and injecting finished records
  into native replay. Native-only traffic is not recorded while JavaScript owns network capture.
- **posthog-kmp:** Included as a wrapper SDK: exposes `captureNetworkHeaders`,
  `captureNetworkBodies` and `maskCapturedNetworkRequest` on common `SessionReplayConfig` and wires
  them to `posthog-android`, `posthog-ios` and `posthog-js` (JS/Wasm).
- **posthog-unity, posthog-godot, posthog-unreal:** Out of scope (`posthog-unity` has only a manual
  `RecordNetworkRequest` helper and no `/config` remote config loader yet, matching
  `session-replay-network-timing`; `posthog-godot` has no session replay; `posthog-unreal` is
  desktop-only with no network telemetry).
- **posthog-js browser:** No change.
- **PostHog app and docs:** Updating the settings support matrix
  (`frontend/src/lib/components/SupportedPlatforms/featureSupport.tsx` in `PostHog/posthog`),
  settings warning copy, and per-SDK blind-spot documentation are follow-ups outside this repo. The
  replay player hides recorded headers while the project toggle is off.
- **Behavior on upgrade:** No header or body is recorded until the app sets a local option and the
  project toggle is on. A project that already has the toggle on for the web sees no change from
  mobile apps that only upgrade.
- **Acceptance adapters:** `acceptance/private/session-replay-privacy.feature` adds `@private`
  `@client` Gherkin scenarios for the seven mobile requirements (without `@sdk:client`, matching
  `acceptance/private/session-replay-network-timing.feature` in `#319`, until harness adapters can
  drive a hooked HTTP client).
