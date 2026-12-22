## Context

Scoping report and cross-SDK plan with the per-SDK findings, backend facts and sizing:
`.claude/plans/replay-network-headers-bodies-mobile-scope.md` and
`.claude/plans/replay-network-headers-bodies-mobile-implementation-plan.md` (local, not committed).

Stacked on `session-replay-network-timing` (`2026-12-15-add-mobile-replay-network-timing`,
[PostHog/sdk-specs#319](https://github.com/PostHog/sdk-specs/pull/319)), which defines the mobile
`rrweb/network@1` timing item, capture gates, request start and duration, URL credential removal
("Recorded URL"), own-ingestion filtering ("Own ingestion requests"), and session, `reset()`,
`optOut()` and `close()` lifecycle rules.

References were fetched and read from remote default branches on 2026-12-22:

| Repository | Ref | Commit |
|---|---|---|
| `posthog-js` (reference + React Native) | `origin/main` | `8307c0dbc` |
| `PostHog/posthog` (backend + replay player) | `origin/master` | `91bf421c399` |
| `posthog-ios` | `origin/main` | `e9a0df47cb` |
| `posthog-android` | `origin/main` | `08300a34` |
| `posthog-flutter` | `origin/main` | `43b46e88` |

Primary `posthog-js` reference files at `8307c0dbc`:
`packages/browser-common/src/replay/network-config.ts`,
`packages/browser-common/src/replay/network-plugin.ts`,
`packages/browser-common/src/replay/denylist.ts`,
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
| D1 | Combining local and remote | Both must be `true`; the local option defaults to `false` | Local `false` wins, else either side enables | The project toggle is shared with the web. An SDK upgrade must not start sending headers or bodies from a shipped app |
| D2 | Network timing off | No headers or bodies, and no body reads | Headers or bodies alone install network capture | One gate (`session-replay-network-timing`, "Capture gates") decides whether a request is recorded. The settings UI already enforces this |
| D3 | Remote value shapes | Boolean `true` only; survives `reset()` | Also per-direction objects and content-type lists | The settings UI writes booleans only, and the public browser options are booleans. Other values fail closed. Project-scoped config survives `reset()` like `masking.mobile` and `capturePerformance` |
| D4 | Over-limit body | Replaced by a marker, never truncated | Same | A cut-off body is broken JSON for the callback |
| D5 | Limit | 1,000,000 bytes per body | Same | Parity. Replay team confirmed via [PostHog/posthog-ios#1190](https://github.com/PostHog/posthog-ios/pull/1190) that PostHog Cloud accepts up to 64 MB per `/s` request (self-hosted defaults to ~1 MB), and both native queues cap batches at 0.9 MiB while sending any single oversized snapshot alone (dropping only on HTTP 413) |
| D6 | Default body scrubber | Ported as is, **case-insensitive** ("compared without regard to case") | Case-insensitive at `8307c0dbc` (`packages/browser-common/src/replay/network-config.ts:251-255`) | Matches `posthog-js` `origin/main` so mixed-case and camelCase keys (`accessToken`, `Password`, `apiKey`, `clientSecret`, `PRIVATE_KEY`) are redacted when no callback is supplied |
| D7 | Host deny list | Ported (16 vendor suffixes, case-insensitive host match) | Same | Parity, low cost |
| D8 | Streamed responses & emission timing (Q1) | Copy only as the app reads; skip `text/event-stream`; hold record emission until EOF, close/cancel or read error; discard partial copy on early close/cancel/error; emit nothing if unread/unclosed; emit bodyless/skipped responses per normal timing rules | Refuses chunked responses and aborts body read at 500 ms | Ordinary API responses often have no declared length. Reading ahead could hang the app; holding until EOF/close/error aligns with `session-replay-network-timing` ("Request start and duration") and `PostHog/posthog-android#1090` |
| D9 | React Native | Capture in JavaScript, native network recording off on iOS and Android meanwhile | n/a | The callback is a JavaScript function, and native iOS capture does not see response bodies of React Native delegate-based `URLSession` tasks (`Libraries/Network/RCTHTTPRequestHandler.mm:97-103`, react-native 0.79.6) |
| D10 | Names | `captureNetworkHeaders`, `captureNetworkBodies`, `maskCapturedNetworkRequest` | `recordHeaders`, `recordBody`, `maskCapturedNetworkRequestFn` | Matches `captureNetworkTelemetry`, and the options use mobile boolean AND semantics rather than the browser merge rule |
| D11 | URL credentials & own ingestion (Q2) | Owned by `session-replay-network-timing` ("Recorded URL" and "Own ingestion requests"); cross-referenced before `maskCapturedNetworkRequest` | URL credentials not stripped; own-ingestion paths ignored | Deduplicates against `PostHog/sdk-specs#319` while ensuring own-ingestion drops and URL credential stripping happen before the callback sees a record |
| D12 | Spec home | Extend `session-replay-privacy` and cross-reference from `session-replay-network-timing` ("Network timing wire format") | n/a | Header/body redaction, scrubbing and masking callbacks belong in `session-replay-privacy`, building on the timing item defined in `session-replay-network-timing` |

## Decisions already fixed by the reference

- The header denylist, the redaction value `redacted`, the scrubber keywords and markers, the
  host-denied marker, the over-limit marker and the callback contract are copied from `posthog-js`.
- Mandatory cleaning (including URL credential removal and own-ingestion filtering from
  `session-replay-network-timing`, sensitive-header redaction, body eligibility and host-deny rules,
  and the 1,000,000-byte size limit) runs before `maskCapturedNetworkRequest` and is not reapplied
  after it.

## Risks / Trade-offs

- The size marker (`[SessionReplay] Body too large to record (> 1000000 bytes)`) is the one the
  `posthog-js` streaming reader writes (`packages/browser-common/src/replay/network-plugin.ts:620-622`
  at `8307c0dbc`). The non-streaming browser path writes a different string
  (`[SessionRecording] Request body too large to record (N bytes)`). The replay player explains the
  first (`frontend/src/scenes/session-recordings/apm/performance-event-utils.ts:327-335` in
  `PostHog/posthog` at `91bf421c399`), so mobile uses it.
- PostHog Cloud accepts up to 64 MB per `/s` replay request, while self-hosted deployments default
  to ~1 MB. Both native queues (`posthog-ios` `PostHog/QueueEndpoint+Factories.swift:30-33` at
  `e9a0df47cb`, `posthog-android`
  `posthog/src/main/java/com/posthog/internal/EndpointSpec.kt:208-212` and
  `posthog/src/main/java/com/posthog/internal/PostHogQueue.kt:328-331` at `08300a34`) cap snapshot
  batches at 0.9 MiB and send any single oversized snapshot alone, dropping it on HTTP 413. A single
  record carrying two 1,000,000-byte bodies can hit HTTP 413 on self-hosted deployments that keep a
  ~1 MB ingress limit.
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
  that do not go through JavaScript `fetch` or `XMLHttpRequest`) while header or body capture is
  enabled.
- No acceptance feature is drafted. The scenarios need a harness that can drive an HTTP client
  inside the SDK under test.
