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
| D1 | Combining local and remote | Both must be `true`; the local option defaults to `false`; checked at request start and re-checked before emission | Local `false` wins, else either side enables | The project toggle is shared with the web. An SDK upgrade must not start sending headers or bodies from a shipped app, and flipping a remote toggle off mid-flight acts as an immediate kill switch |
| D2 | Network timing off | No headers or bodies, and no body reads | Headers or bodies alone install network capture | One gate (`session-replay-network-timing`, "Capture gates") decides whether a request is recorded. The settings UI already enforces this |
| D3 | Remote value shapes | Boolean `true` only; `/config` endpoint only (not `/flags`); survives `reset()` | Also per-direction objects and content-type lists | The settings UI writes booleans only, and the public browser options are booleans. Other values fail closed. Project-scoped config survives `reset()` like `masking.mobile` and `capturePerformance` |
| D4 | Over-limit body | Replaced by a marker, never truncated | Same | A cut-off body is broken JSON for the callback |
| D5 | Limit | 1,000,000 raw bytes per body; strict text decoding (omit undecoded `Content-Encoding` and invalid UTF-8) | 1,000,000 bytes; lossy `TextDecoder` after browser decompression | Parity on cap while preventing lossy `U+FFFD` JSON expansion (~2.4–3.8 MB) or unscrubbed compressed secrets. Replay team confirmed via [PostHog/posthog-ios#1190](https://github.com/PostHog/posthog-ios/pull/1190) that PostHog Cloud's `capture-replay` Kafka/decompressed limit is 64 MB (`/s` HTTP wire cap is 25 MB at `rust/capture/src/router.rs:45,389-390`), whereas self-hosted defaults to 1,000,000 bytes (`rust/capture/src/config.rs:632-633`); both native queues cap batches at 0.9 MiB and send single oversized snapshots alone (dropping on HTTP 413) |
| D6 | Default body scrubber | Ported with Mastercard `2221–2720` 2-series BIN extension: card-network prefixes + Luhn, US SSN with boundary guards, and **case-insensitive** 11-keyword match; skips host-deny and size-limit placeholder markers | Same detectors at `716704661` (`packages/browser-common/src/replay/network-config.ts:242-258`, `packages/browser-common/src/utils/autocapture-utils.ts:842-880,1095-1155`, `packages/core/src/utils/sensitive-values.ts:5-7,29-46`, except `sensitive-values.ts:5` currently has `5[1-5]` only and runs over markers at `network-config.ts:369`) | Closes a real Mastercard 2-series PAN gap (with a `@posthog/core` follow-up to align `posthog-js`), avoids 10% epoch-ms false redaction, catches `accessToken`/`Password`, and preserves `<hostname> is in deny list` explanations in the player |
| D7 | Host deny list & rule precedence | Ported (16 vendor suffixes, case-insensitive host match); precedence: absent/bodyless (`Content-Length: 0`)/excluded -> omit without body-capture wrapping, else denied host -> deny marker, else `> 1,000,000` -> size marker, else bounded copy (existing zero-copy timing wrappers under `session-replay-network-timing` remain allowed on non-bodyless, non-SSE responses) | Matches `XMLHttpRequest` (`network-plugin.ts:253,305-312,599-602,646-651`); `fetch` marks a bodyless request to a denied host (`:789-792,991-1001`) | Eliminates conflicting wire outputs without breaking `posthog-android`'s `PostHogNetworkTimingResponseBody` (`#1090`) |
| D8 | Streamed responses & emission timing (Q1) | Copy only as the app reads; skip `text/event-stream`; hold record emission (using completion/close/error as `duration` end) until EOF, client completion, or uncompressed `Content-Length` bytes read (never compressed wire `Content-Length`), close/cancel or read error; discard partial copy on early close/cancel/error while forwarding transport errors unchanged; emit nothing if unread/unclosed; emit bodyless/skipped responses per normal timing rules | Refuses chunked responses and aborts body read at 500 ms | Ordinary API responses often have no declared length, and transparently decompressed streams on Dart/iOS retain compressed `Content-Length` headers; holding until uncompressed completion aligns with `session-replay-network-timing` and `PostHog/posthog-android#1090` |
| D9 | React Native | Key JS ownership statically on **local configuration** (`captureNetworkHeaders === true`, `captureNetworkBodies === true`, or `maskCapturedNetworkRequest` supplied), turning native network recording off once at `setup()` on iOS and Android | n/a | Native `setup()` is one-shot across an async RN bridge and JS/native fetch `/config` independently; static local ownership eliminates cross-bridge duplicate/drop races and ensures `maskCapturedNetworkRequest` is never bypassed |
| D10 | Names | `captureNetworkHeaders`, `captureNetworkBodies`, `maskCapturedNetworkRequest` | `recordHeaders`, `recordBody`, `maskCapturedNetworkRequestFn` | Matches `captureNetworkTelemetry`, and the options use mobile boolean AND semantics rather than the browser merge rule |
| D11 | URL credentials, fragments & own ingestion (Q2) | Owned by `session-replay-network-timing` ("Recorded URL" and "Own ingestion requests"); cross-referenced before `maskCapturedNetworkRequest` | URL credentials not stripped; browser `PerformanceResourceTiming.name` omits fragments; own-ingestion paths ignored | Deduplicates against `PostHog/sdk-specs#319` while ensuring own-ingestion drops and URL credential and `#fragment` stripping happen before the callback sees a record |
| D12 | Spec home | Extend `session-replay-privacy` and cross-reference from `session-replay-network-timing` ("Network timing wire format") | n/a | Header/body redaction, scrubbing and masking callbacks belong in `session-replay-privacy`, building on the timing item defined in `session-replay-network-timing` |

## Decisions already fixed by the reference

- The header denylist, the redaction value `redacted`, the payment-card/SSN and keyword scrubbers
  and their markers, the host-denied marker, the over-limit marker and the callback contract are
  copied from `posthog-js`.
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
- Acceptance scenarios in `acceptance/private/session-replay-privacy.feature` carry legacy
  `@private @client` tags without `@sdk:client` (matching
  `acceptance/private/session-replay-network-timing.feature` in `#319`) until harness adapters can
  drive a hooked HTTP client.
