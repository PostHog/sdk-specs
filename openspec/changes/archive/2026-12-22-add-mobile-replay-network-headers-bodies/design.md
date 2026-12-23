## Context

Stacked on `session-replay-network-timing` (`2026-12-15-add-mobile-replay-network-timing`,
[PostHog/sdk-specs#319](https://github.com/PostHog/sdk-specs/pull/319)), which defines the mobile
`rrweb/network@1` timing item, capture gates, request start and duration, URL credential and
`#fragment` removal ("Recorded URL"), own-ingestion filtering ("Own ingestion requests"), and
session, `reset()`, `optOut()` and `close()` lifecycle rules.

References were fetched and read from remote default branches on 2026-12-22:

| Repository | Ref | Commit |
|---|---|---|
| `posthog-js` (reference + React Native) | `origin/main` | `716704661` |
| `PostHog/posthog` (backend + replay player) | `origin/master` | `91bf421c399` |
| `posthog-ios` | `origin/main` | `e9a0df47cb` |
| `posthog-android` (includes `#1089` and `#1090`) | `origin/main` | `0175fcc83` |
| `posthog-flutter` | `origin/main` | `43b46e88` |
| `posthog-kmp` | `origin/main` | `1099925` |

Primary `posthog-js` reference files at `716704661`:
`packages/browser-common/src/replay/network-config.ts`,
`packages/browser-common/src/replay/network-plugin.ts`,
`packages/browser-common/src/replay/denylist.ts`,
`packages/browser-common/src/utils/autocapture-utils.ts`,
`packages/core/src/utils/sensitive-values.ts`,
`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts`,
`packages/types/src/posthog-config.ts` and `packages/types/src/session-recording.ts`, with covering
tests under `packages/browser/src/__tests__/extensions/replay/`. Every requirement in the delta
cites the reference lines and covering test, or states that it is new mobile behavior.

## Goals / Non-Goals

**Goals:** one privacy contract for headers and bodies on mobile that is as close to the browser as
the platforms allow; exact strings (redaction value, markers, wire keys) so the replay player
explains mobile records the same way; clean composition with `session-replay-network-timing` with
zero duplicated requirements.

**Non-Goals:** how each platform hooks its network stack; which HTTP clients each SDK covers;
network timing rules owned by `session-replay-network-timing`.

## Decisions

Decided on 2026-12-15 and refreshed on 2026-12-22.

| # | Question | Decision | posthog-js | Why |
|---|---|---|---|---|
| D1 | Combining local and remote | Both must be `true`; the local option defaults to `false`; checked at request start and re-checked before `maskCapturedNetworkRequest` and again after it returns before queueing or emitting; session replay must stay continuously active from request start until the record is placed in a replay batch (excluding background capture pauses and automatic session rotation while replay remains enabled), discarding partial copies and dropping the entire record if an explicit stop was in effect at start or any replay stop occurred at or after request start even if restarted (matching `session-replay-network-timing`, "Capture gates", for explicit `stopSessionRecording()` and extending full-record drop to active-to-inactive stops whenever mobile header/body capture resolved enabled at start or `maskCapturedNetworkRequest` is supplied), while omitting headers/bodies without copying body bytes for that request if inactive at start with no explicit stop in effect | Local `false` wins, else either side enables | The project toggle is shared with the web. An SDK upgrade must not start sending headers or bodies from a shipped app, flipping a remote toggle off mid-flight acts as an immediate kill switch, and stopping replay around a sensitive request drops it completely even when replay restarts (`posthog-android` `0175fcc83` currently checks `isSessionReplayActive()` only at completion) |
| D2 | Network timing off | No headers or bodies, and no body reads | Headers or bodies alone install network capture | One gate (`session-replay-network-timing`, "Capture gates") decides whether a request is recorded. The settings UI already enforces this |
| D3 | Remote value shapes | Boolean `true` only; `/config` endpoint only (not `/flags`); survives `reset()` | Also per-direction objects and content-type lists | The settings UI writes booleans only, and the public browser options are booleans. Other values fail closed. Project-scoped config survives `reset()` like `masking.mobile` and `capturePerformance` |
| D4 | Over-limit body | Replaced by a marker, never truncated | Same | A cut-off body is broken JSON for the callback |
| D5 | Limit | 1,000,000 raw bytes per body; strict text decoding (omit undecoded `Content-Encoding`, invalid UTF-8, and — as a best-effort heuristic for unlabelled binary payloads — ASCII control characters other than `\t`, `\n`, `\r`: `U+0000`–`U+0008`, `U+000B`–`U+000C`, `U+000E`–`U+001F`, `U+007F`) | 1,000,000 bytes; lossy `TextDecoder` after browser decompression | Parity on cap while preventing lossy `U+FFFD` JSON expansion (~2.4–3.8 MB), unscrubbed compressed secrets, or most unlabelled multi-field binary protobuf payloads (whose tags/lengths fall in `0x00`–`0x1F` and have no field names for keyword redaction) slipping through without a `Content-Type`. Replay team confirmed via [PostHog/posthog-ios#1190](https://github.com/PostHog/posthog-ios/pull/1190) that PostHog Cloud's `capture-replay` Kafka/decompressed limit is 64 MB (`/s` HTTP wire cap is 25 MB at `rust/capture/src/router.rs:45,389-390`), whereas self-hosted defaults to 1,000,000 bytes (`rust/capture/src/config.rs:632-633`); both native queues cap batches at 0.9 MiB and send single oversized snapshots alone (dropping on HTTP 413) |
| D6 | Default body scrubber | Ported with Mastercard `2221–2720` 2-series BIN extension: card-network prefixes + Luhn, US SSN with boundary guards, and **case-insensitive** 11-keyword match; skips host-deny and size-limit placeholder markers | Same detectors at `716704661` (`packages/browser-common/src/replay/network-config.ts:242-258`, `packages/browser-common/src/utils/autocapture-utils.ts:842-880,1095-1155`, `packages/core/src/utils/sensitive-values.ts:5-7,29-46`, except `sensitive-values.ts:5` currently has `5[1-5]` only and runs over markers at `network-config.ts:369`) | Closes a real Mastercard 2-series PAN gap (with a `@posthog/core` follow-up to align `posthog-js`), avoids 10% epoch-ms false redaction, catches `accessToken`/`Password`, and preserves `<hostname> is in deny list` explanations in the player |
| D7 | Host deny list & rule precedence | Ported (16 vendor suffixes, case-insensitive host match); precedence: absent/bodyless (`Content-Length: 0`)/excluded (including protobuf, ConnectRPC and gRPC content types `application/proto`, `+proto`, `application/x-protobuf`, `application/protobuf`, `application/x-google-protobuf`, `application/vnd.google.protobuf`, `application/grpc` via case-insensitive `contains`) -> omit without body-capture wrapping, else denied host -> deny marker, else `> 1,000,000` -> size marker, else bounded copy (existing zero-copy timing wrappers under `session-replay-network-timing` remain allowed on non-bodyless responses, including `text/event-stream`) | Matches `XMLHttpRequest` (`network-plugin.ts:253,305-312,599-602,646-651`); `fetch` marks a bodyless request to a denied host (`:789-792,991-1001`) | Eliminates conflicting wire outputs, skips protobuf/ConnectRPC/gRPC without buffering, and avoids breaking `posthog-android`'s `PostHogNetworkTimingResponseBody` (`#1090`), whose `hasBodyToRead` does not inspect `Content-Type` |
| D8 | Streamed responses & emission timing (Q1) | Copy only as the app reads; skip `text/event-stream`; hold record emission (using completion/close/error as `duration` end) until EOF, client completion, or uncompressed `Content-Length` bytes read (never compressed wire `Content-Length`), close/cancel or read error; discard partial copy on early close/cancel/error while forwarding transport errors unchanged; emit nothing if unread/unclosed; emit bodyless/skipped responses per normal timing rules | Refuses chunked responses and aborts body read at 500 ms | Ordinary API responses often have no declared length, and transparently decompressed streams on Dart/iOS retain compressed `Content-Length` headers; holding until uncompressed completion aligns with `session-replay-network-timing` and `PostHog/posthog-android#1090` |
| D9 | React Native | Key JS ownership statically on **local configuration** (`captureNetworkHeaders === true`, `captureNetworkBodies === true`, or `maskCapturedNetworkRequest` supplied), turning native network recording off once at `setup()` on iOS and Android | n/a | Native `setup()` is one-shot across an async RN bridge and JS/native fetch `/config` independently; static local ownership eliminates cross-bridge duplicate/drop races and ensures `maskCapturedNetworkRequest` is never bypassed (combined with D15's local state mirror) |
| D10 | Names | `captureNetworkHeaders`, `captureNetworkBodies`, `maskCapturedNetworkRequest` | `recordHeaders`, `recordBody`, `maskCapturedNetworkRequestFn` | Matches `captureNetworkTelemetry`, and the options use mobile boolean AND semantics rather than the browser merge rule |
| D11 | URL credentials, fragments & own ingestion (Q2) | Owned by `session-replay-network-timing` ("Recorded URL" and "Own ingestion requests"); cross-referenced before `maskCapturedNetworkRequest` | URL credentials not stripped; browser `PerformanceResourceTiming.name` omits fragments; own-ingestion paths ignored | Deduplicates against `PostHog/sdk-specs#319` while ensuring own-ingestion drops and URL credential and `#fragment` stripping happen before the callback sees a record |
| D12 | Spec home | Extend `session-replay-privacy` and cross-reference from `session-replay-network-timing` ("Network timing wire format") | n/a | Header/body redaction, scrubbing and masking callbacks belong in `session-replay-privacy`, building on the timing item defined in `session-replay-network-timing` |
| D13 | Mobile header denylist additions | Add exact header name `location` (13 exact names total) and substrings `appcheck` and `jwt` (15 substrings total), case-insensitive, keeping `Content-Location` and `X-*-Location` unredacted | 12 unique exact names (`authorization` duplicated at `network-config.ts:89,91`) and 13 substrings (`network-config.ts:120-134`) | Native clients that do not follow `3xx` redirects can read `Location: myapp://callback?code=...#access_token=...` even though fragments are stripped from request URLs, and mobile apps send `X-Firebase-AppCheck` and `X-JWT*` tokens; tracked as a `posthog-js` follow-up |
| D14 | Post-copy scrubbing and callback threading | Run header redaction, strict text decoding and control-character checking, default body scrubbing, `maskCapturedNetworkRequest`, and record serialization asynchronously off the app's HTTP request, response delivery, `read()`, and `close()` paths: a serial SDK background queue/single-thread executor on multi-threaded native SDKs (`posthog-ios`, `posthog-android`), or a later event-loop task (macrotask / `Timer.run`, never a microtask) on single-threaded JS/Dart runtimes (`posthog-react-native`, `posthog-flutter`); capture session attribution and lifecycle snapshot on the HTTP hook; bound the in-memory-only pending post-copy queue to `32` records and `16,000,000` copied body bytes (including any record currently executing post-copy steps or `maskCapturedNetworkRequest`, dropping newest record on overflow); re-check runtime capture/lifecycle gates after `maskCapturedNetworkRequest` returns (stripping headers/bodies if only `networkPayloadCapture` turned off; dropping the record if replay stopped or stopped and restarted, timing capture turned off, or lifecycle was invalidated) | Runs off the host request promise/callback path | Prevents a slow callback or 1 MB body decode/scrub from stalling the app's HTTP calls, avoids unbounded memory growth under slow callbacks, avoids session misattribution on rotation, and prevents stale records from landing after stop/opt-out/reset/close (`posthog-android` `0175fcc83` builds the timing record inside `read()`/`close()` at `PostHogOkHttpInterceptor.kt:78-79` and `PostHogNetworkTimingResponseBody.kt:49-63`) |
| D15 | Wrapper SDK local replay-active mirror | Native pushes `replayActive`, `optedOut`, `explicitlyStopped`, monotonic `replayActivationGeneration` (`0` before first activation, incremented on each activation, never reset on stop), monotonic `stopGeneration` (`0` initially, incremented on every replay stop or `stopSessionRecording()` call when not opted out even before activation), process-monotonic `lifecycleGeneration` (`0` on first `setup()`, incremented on every `reset()`, `optOut()`, `optIn()`, `close()`, and subsequent `setup()`, never reset), and native-owned remote gates to managed layers (`posthog-react-native`, `posthog-flutter`); managed `stopSessionRecording()` transitions immediately (including out of `unknown`) into `known-inactive` with `explicitlyStopped = true` and holds against stale pre-stop pushes until native confirms or reconciles a no-op/error, managed `reset()`/`optOut()`/`close()` invalidates locally until synced, and managed `startSessionRecording()` syncs native mirror state before resolving; managed layers snapshot three mutually exclusive start states (`unknown`, `known-inactive`, `active`), treat `unknown`/`known-inactive` as off (dropping `known-inactive` when `explicitlyStopped` is `true`, and dropping `unknown` locally when `maskCapturedNetworkRequest` is supplied), re-check before and after `maskCapturedNetworkRequest`, and forward the start state plus `replayActivationGeneration`, `stopGeneration`, and `lifecycleGeneration` (all three absent/`null` when `unknown`) so native always drops on gate/lifecycle failure and checks each start state exhaustively: `active` drops on `lifecycleGeneration`, `replayActivationGeneration`, or `stopGeneration` change and otherwise strips only when `networkPayloadCapture` is off; `known-inactive` drops if `explicitlyStopped` is `true` or `lifecycleGeneration`/`stopGeneration` changed and otherwise strips headers/bodies; `unknown` (without a callback) drops fail-closed whenever `explicitlyStopped` is `true`, `stopGeneration > 0`, or `lifecycleGeneration > 0` (clock-free) and otherwise strips headers/bodies | n/a | `isSessionReplayActive()` is async across the RN bridge (`posthog-rn.ts:3973-3990` at `716704661`) and Flutter `MethodChannel` (`posthog_flutter_io.dart:1372-1384` at `43b46e88`); awaiting it at request start would stall outgoing requests or break synchronous `XHR.send()`, and the monotonic `replayActivationGeneration`, `stopGeneration`, and `lifecycleGeneration` tokens plus `optedOut`/`explicitlyStopped`, stale-push hold, and `unknown`+callback local drop prevent stop-and-restart, callback bypass, and cross-session leaks across a bridge hop without cross-clock comparisons |

## Decisions already fixed by the reference

- The header denylist (plus mobile additions `location`, `appcheck` and `jwt` in D13), the
  redaction value `redacted`, the payment-card/SSN and keyword scrubbers and their markers, the
  host-denied marker, the over-limit marker and the callback contract are copied from `posthog-js`.
- Mandatory cleaning (including URL credential and `#fragment` removal and own-ingestion filtering
  from `session-replay-network-timing`, sensitive-header redaction, body eligibility and host-deny
  rules, and the 1,000,000-byte size limit) runs before `maskCapturedNetworkRequest` and is not
  reapplied after it.

## Risks / Trade-offs

- The size marker (`[SessionReplay] Body too large to record (> 1000000 bytes)`) is the one the
  `posthog-js` streaming reader writes (`packages/browser-common/src/replay/network-plugin.ts:620-622`
  at `716704661`). The non-streaming browser path writes a different string
  (`[SessionRecording] Request body too large to record (N bytes)`). The replay player explains the
  first (`frontend/src/scenes/session-recordings/apm/performance-event-utils.ts:327-335` in
  `PostHog/posthog` at `91bf421c399`), so mobile uses it.
- `/s` enforces a 25 MB HTTP request body limit (`RECORDING_BODY_SIZE` in
  `rust/capture/src/router.rs:45,389-390` at `91bf421c399`), while PostHog Cloud configures a 64 MB
  decompressed/Kafka message limit ([PostHog/posthog-ios#1190](https://github.com/PostHog/posthog-ios/pull/1190))
  and self-hosted deployments default to 1,000,000 bytes decompressed
  (`rust/capture/src/config.rs:632-633`, `rust/capture/src/setup.rs:216-218`). Both native queues
  (`posthog-ios` `PostHog/QueueEndpoint+Factories.swift:30-33` at `e9a0df47cb`, `posthog-android`
  `posthog/src/main/java/com/posthog/internal/EndpointSpec.kt:208-212` and
  `posthog/src/main/java/com/posthog/internal/PostHogQueue.kt:328-331` at `0175fcc83`) cap snapshot
  batches at 0.9 MiB and send any single oversized snapshot alone, dropping it on HTTP 413. Even a
  single 1,000,000-byte body plus its `$snapshot` JSON envelope exceeds 1,000,000 decompressed
  bytes, so self-hosted deployments that keep the default 1 MB Kafka limit will reject near-limit
  body snapshots with HTTP 413.
- Headers the platform adds after the capture hook (such as cookie-jar `Cookie`, default
  `User-Agent` or `Accept-Encoding`) are invisible to every mobile mechanism studied. The denylist
  cannot be tested against them, and SDK docs must state that they are not recorded.
- A masking callback replaces the default scrubber, so an app with a callback is responsible for
  secrets in bodies. Without a callback, the case-insensitive keyword scrubber (`auth`, `token`,
  `password`, etc.) errs on the side of redacting entire JSON bodies whose keys or values contain
  those substrings (such as `accessToken` or `author`).
- When copying an eligible response body as the app reads it, record emission waits until the body
  reaches EOF, is closed or cancelled, or fails with a read error. If the app never reads or closes
  the response stream, or the process is killed first, no record is emitted.
- React Native loses timing for native-only traffic (such as native image loads or native modules
  that do not go through JavaScript `fetch` or `XMLHttpRequest`) whenever local
  `captureNetworkHeaders` is `true`, local `captureNetworkBodies` is `true`, or
  `maskCapturedNetworkRequest` is supplied.
- Redacting exact `location` (D13) also redacts `201 Created` `Location` headers (for example,
  newly created resource URLs) in addition to unfollowed `3xx` redirect targets. That trade-off
  protects OAuth codes and fragments carried in `3xx` `Location` headers without requiring
  status-specific header redaction rules; aligning `posthog-js` with `location`, `appcheck` and
  `jwt` is a follow-up.
- Step 4's ASCII control-character check (`U+0000`–`U+0008`, `U+000B`–`U+000C`, `U+000E`–`U+001F`,
  `U+007F`) is a best-effort heuristic for unlabelled binary payloads (D5). A protobuf message
  without a matching `Content-Type` whose wire bytes use only field 1 (`0x0A`) or fields 4–15
  (`0x22`–`0x7A`) and string lengths `9`, `10`, `13`, or `32`–`126` contains no disallowed control
  characters and will pass Step 4 and the default keyword scrubber; apps sending unlabelled protobuf
  payloads should supply `maskCapturedNetworkRequest`. Conversely, Step 4's control-character check
  also omits text formats that embed raw ASCII control delimiters such as RFC 7464 JSON text
  sequences (`U+001E`), SignalR JSON frames (`U+001E`), ANSI-escaped logs (`U+001B`), and form-feed
  text (`U+000C`), failing closed on the privacy-safe side.
- Running post-copy scrubbing and `maskCapturedNetworkRequest` on a serial SDK background queue or
  single-thread executor on multi-threaded native SDKs (D14) means callbacks run off the main and
  caller threads, so apps providing a callback must keep it thread-safe. Under sustained slow
  callbacks, records beyond the bounded pending queue (`32` records or `16,000,000` copied body
  bytes) drop newest-first rather than blocking the app or growing memory without bound. On
  single-threaded JS/Dart runtimes, deferring to a later event-loop task avoids delaying response
  delivery, `read()`, or `close()`, though synchronous work inside the callback still shares that
  single thread once the task runs.
- Treating an unknown or uninitialized wrapper SDK state mirror as `false` (off) for payload capture (D15) means requests sent immediately after launch before native reports replay-active state omit headers and bodies rather than stalling outgoing HTTP calls across the bridge or method channel, are dropped locally when `maskCapturedNetworkRequest` is supplied (so unmasked URLs never bypass the callback), and are dropped fail-closed on native receipt whenever `explicitlyStopped` is `true`, `stopGeneration > 0`, or `lifecycleGeneration > 0`.
- Acceptance scenarios in `acceptance/private/session-replay-privacy.feature` carry legacy
  `@private @client` tags without `@sdk:client` (matching
  `acceptance/private/session-replay-network-timing.feature` in `#319`) until harness adapters can
  drive a hooked HTTP client.
