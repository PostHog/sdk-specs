## MODIFIED Requirements

### Requirement: Mobile replay network masking callback

Where a mobile SDK implements mobile replay header or body capture, it SHALL offer a network capture
masking callback, following the contract in "Browser replay network body scrubber replacement"; a
mobile SDK that records network timing only MAY offer it (see `session-replay-network-timing`,
"Recorded URL"). The callback option is named `maskCapturedNetworkRequest` on every mobile SDK that
offers it; its parameter and return types and its place in the configuration follow each platform.
The callback receives one captured network request record (with its URL, method, status when
present, timing fields, and any recorded headers and bodies) and returns the record to emit or a
null value (`null` / `nil` / `undefined` per platform) to drop it.

The SDK MUST run mandatory filtering and cleaning before invoking `maskCapturedNetworkRequest`:

1. Requests not recorded under `session-replay-network-timing` — including own-ingestion requests
   dropped under `session-replay-network-timing` ("Own ingestion requests") and non-`http(s)` or
   WebSocket requests excluded under `session-replay-network-timing` ("Recorded URL") — MUST NOT
   reach `maskCapturedNetworkRequest`.
2. User credentials (`user:password@` and `user@`) and the URL fragment (`#fragment`) MUST already
   be stripped from the request URL under `session-replay-network-timing` ("Recorded URL") before
   `maskCapturedNetworkRequest` sees the record.
3. The pre-emission re-check of resolved header and body settings and continuous active session
   replay MUST already have dropped any request where an explicit stop was in effect at request
   start or any replay stop occurred at or after request start before the callback runs (even if
   restarted before the callback runs), dropped on wrapper SDKs any request whose managed mirror is
   still `unknown` when `maskCapturedNetworkRequest` is supplied, and omitted any headers or bodies
   whose setting turned off or when session replay was inactive at request start with no explicit
   stop in effect under "Mobile replay header and body capture is opt-in", sensitive request and
   response headers MUST already be redacted under "Mobile replay redacts sensitive headers", body
   eligibility and host-deny rules MUST already be applied under "Mobile replay records only bodies
   it can read without affecting the app", and over-limit bodies MUST already be replaced with the
   size marker under "Mobile replay bounds the size of a recorded body".

The SDK MUST NOT reapply those content cleaners (URL credential and fragment stripping,
sensitive-header redaction, body eligibility, host deny, or size limit) after
`maskCapturedNetworkRequest`: the callback is responsible for any data it adds or restores.

By contrast, runtime capture and lifecycle gates — resolved header and body settings, continuous
active session replay, `isSessionReplayActive()`, opt-out, `reset()`, and `close()` — are not
content cleaners and MUST be checked both before invoking `maskCapturedNetworkRequest` and again
after it returns, before queueing or emitting `$snapshot`. If `recordHeaders` or `recordBody`
turned off while the callback was queued or running (with continuous session replay, timing gates,
and lifecycle still valid), the SDK MUST strip the affected `requestHeaders`/`responseHeaders`
and/or `requestBody`/`responseBody` from the returned record; if session replay is stopped or
stopped and restarted while the callback was queued or running (within the stop-drop scope defined
in "Mobile replay header and body capture is opt-in" for non-explicit active-to-inactive stops), or
network timing capture is off, or `optOut()`, `reset()`, or `close()` invalidated the request, the
SDK MUST drop the record.

When `maskCapturedNetworkRequest` is not supplied, the SDK MUST apply the default body-content
scrubber to each captured body string (skipping absent bodies, `<hostname> is in deny list` markers,
and `[SessionReplay] Body too large to record (> 1000000 bytes)` markers):

1. **Payment-card and US SSN check:** The SDK checks whether the body contains a payment-card number
   or a US social security number, and if either matches, replaces the whole body with
   `[SessionRecording] <Request|Response> body redacted`:
   - **Payment card:** For each match of
     `(^|[^0-9A-Za-z_])([0-9][0-9 -]*[0-9])(?=$|[^0-9A-Za-z_])` (where an inner space or hyphen may
     serve as the non-identifier boundary, matching `posthog-js` backtracking), strip spaces (` `)
     and hyphens (`-`) from the captured run (`group 2`) and test every 13-, 14-, 15-, 16-, and 19-digit
     contiguous substring. A substring matches when it passes the Luhn check and matches one of the
     card-network prefix patterns: Visa `4[0-9]{12}(?:[0-9]{3}){0,2}`, Mastercard
     `(?:5[1-5][0-9]{2}|222[1-9]|22[3-9][0-9]|2[3-6][0-9]{2}|27[01][0-9]|2720)[0-9]{12}`, Discover
     `6(?:011|5[0-9]{2})[0-9]{12}`, American Express `3[47][0-9]{13}`, Diners Club
     `3(?:0[0-5]|[68][0-9])[0-9]{11}`, or JCB `(?:2131|1800|35[0-9]{3})[0-9]{11}`.
   - **US SSN:** Match `(?!000|666)[0-9]{3}-?(?!00)[0-9]{2}-?(?!0000)[0-9]{4}` where neither the
     character immediately before nor the character immediately after is an ASCII digit (`[0-9]`),
     ignoring any match where both the character immediately before and the character immediately
     after are ASCII identifier characters (`[0-9A-Za-z_]`, which excludes UUID fragments).
2. **Keyword check:** Otherwise, if the body contains one of the 11 keywords `password`, `secret`,
   `passwd`, `api_key`, `apikey`, `auth`, `credentials`, `mysql_pwd`, `privatekey`, `private_key`,
   `token` in that list order, **compared without regard to case**, the SDK replaces the whole body
   with `[SessionRecording] <Request|Response> body redacted as might contain: <keyword>` (where
   `<keyword>` is the matched lower-case keyword from the list).

When `maskCapturedNetworkRequest` is supplied, it replaces the default body-content scrubber: the
SDK MUST NOT run the scrubber before or after the callback.

Returning a null value from `maskCapturedNetworkRequest` MUST drop the record. If
`maskCapturedNetworkRequest` throws or raises an error, the SDK MUST catch it per record, drop that
record, and MUST NOT record the unmasked input or fall back to the default scrubber. The error MUST
NOT escape to the app or affect its HTTP request, and subsequent requests MUST continue to be
processed normally. The SDK logs the callback failure at most once per recorder instance and MUST
NOT log the record or its contents.

`maskCapturedNetworkRequest` and every rule above MUST run before the record is added to the replay
(`$snapshot`) queue, written to disk or passed across an SDK boundary. In a wrapper or hybrid SDK
(`posthog-flutter`, `posthog-react-native`), they MUST run in the managed layer that captured the
request before the record crosses the native bridge.

After capturing request/response timestamps, the session attribution and lifecycle snapshot (per
`session-replay-network-timing`, "Delivery and session"), and bounded body bytes on the HTTP hook
(so automatic session rotation during a slow callback does not misattribute the request to a later
session), header redaction, strict text decoding and control-character checking, default body
scrubbing, `maskCapturedNetworkRequest`, and record serialization MUST NOT block or delay the app's
HTTP request, response delivery, `read()`, or `close()`:

- On multi-threaded native SDKs (`posthog-ios`, `posthog-android`), those post-copy steps MUST run
  asynchronously on a serial SDK background queue or single-thread executor (invoking
  `maskCapturedNetworkRequest` at most one record at a time per SDK instance, off the main and HTTP
  caller threads).
- On single-threaded JavaScript or Dart runtimes (`posthog-react-native`, `posthog-flutter`), those
  post-copy steps MUST be scheduled on a later event-loop task (a macrotask or `Timer.run`, never a
  microtask) after returning the response, `read()`, or `close()` result to the caller; once that
  later task runs, synchronous work inside `maskCapturedNetworkRequest` shares the single JS or Dart
  thread.

The SDK MUST bound the pending post-copy queue to at most `32` records that carry copied body
bytes, at most `1,024` records that carry none (timing-only records, and records whose only body is
one of the SDK's own size-limit or denied-host placeholder markers, which are not copied bodies and
count as `0` bytes), and at most `16,000,000` copied body bytes (or tighter SDK-documented caps),
counting any record currently executing post-copy steps or `maskCapturedNetworkRequest`. The
pending post-copy queue is in memory only and MUST NOT be persisted to disk. When enqueuing a newly
completed request would exceed any of those bounds, the SDK MUST drop that newest pending network
record whole — its timing fields included, never downgraded to a timing-only record, because a
`maskCapturedNetworkRequest` callback or a `beforeSend` hook that decides by body content would
otherwise have nothing to inspect — discarding its copied body bytes, without blocking the app's
HTTP thread or affecting already-queued records. Because a record with no copied body reserves
`0` bytes, the byte cap alone MUST NOT drop such a record; only the record counts do.

A record's reserved copied body bytes MUST stay reserved until that record has left memory: until
the replay (`$snapshot`) queue has written it to disk, or it was discarded or refused before that.
Releasing them when post-copy steps and `maskCapturedNetworkRequest` finish is not sufficient,
because a replay queue that writes and uploads on a single thread leaves every new body waiting in
memory behind a slow upload. A record that a `beforeSend` hook drops frees its bytes right away.
The record slot itself MAY be released earlier, as soon as post-copy is done (`posthog-android`
`posthog/src/main/java/com/posthog/internal/replay/PostHogReplayNetworkCaptureProcessor.kt:76-98`),
or together with the bytes (`posthog-ios`
`PostHog/Replay/PostHogReplayNetworkLifecycle.swift:636-643,796-812`). Masking that makes a body
larger MUST be re-checked against the byte cap, and a record that no longer fits MUST be dropped
whole on the same rule. `posthog-flutter`
(`posthog_flutter/lib/src/replay/network_capture_queue.dart:15-20`) currently applies a single
`32`-record cap to every pending record and has no separate timing-only cap; the two native caps
above are the contract. (`posthog-android` at
`0175fcc83` currently builds the timing record synchronously inside `read()` and `close()` at
`posthog/src/main/java/com/posthog/PostHogOkHttpInterceptor.kt:78-79` and
`posthog/src/main/java/com/posthog/internal/PostHogNetworkTimingResponseBody.kt:49-63`.)

Reference: callback contract `packages/types/src/posthog-config.ts:955-963` and
`packages/browser-common/src/replay/network-config.ts:309-369`, tests
`packages/browser/src/__tests__/extensions/replay/config.test.ts:390-404,406-433,476-509,718-758`.
Case-insensitive default scrubber, payment-card and SSN detectors
`packages/browser-common/src/replay/network-config.ts:104-116,242-270`,
`packages/browser-common/src/utils/autocapture-utils.ts:842-880,1095-1155`, and
`packages/core/src/utils/sensitive-values.ts:5-7,29-46`, tests
`packages/browser/src/__tests__/extensions/replay/config.test.ts:435-474,529-583`. Throw handling
and log-once `packages/browser-common/src/replay/network-plugin.ts:1161-1175`, tests
`packages/browser/src/__tests__/extensions/replay/external/network-plugin.test.ts:772-868,1195-1237`.
All `posthog-js` `origin/main` `716704661`. Including Mastercard's `2221–2720` 2-series BIN range
(in addition to `5[1-5][0-9]{14}` in `packages/core/src/utils/sensitive-values.ts:5`) and 19-digit
Visa PANs (extending `4[0-9]{12}(?:[0-9]{3})?` and `maxCCLength = 16` in
`packages/core/src/utils/sensitive-values.ts:5,12` on `posthog-js` `origin/main` `f69c911a4`; both
extensions are tracked for alignment in `@posthog/core`), skipping host-deny and size-limit
placeholder markers in the scrubber
(rather than running `scrubPayloads` over placeholder strings as in
`packages/browser-common/src/replay/network-config.ts:369`, which would overwrite a denied subdomain
like `auth.segment.io is in deny list` with a keyword-redacted marker), and running all cleaning and
the callback before crossing a wrapper bridge are deliberate mobile rules. The browser's
initial-entry fallback and deprecated `maskNetworkRequestFn` shim have no mobile counterpart.

#### Scenario: The default scrubber runs without a callback
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `some body with password`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `[SessionRecording] Request body redacted as might contain: password`

#### Scenario: The default scrubber matches keywords without regard to case
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"accessToken":"abc"}` and its response body is `{"Password":"secret"}`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `[SessionRecording] Request body redacted as might contain: token`
- **AND** the recorded `responseBody` is `[SessionRecording] Response body redacted as might contain: password`

#### Scenario: The default scrubber redacts payment cards and SSNs
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"note":"card1 4242 4242 4242 4242 3rd floor"}` and its response body is `{"ssn":"123456789"}`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `[SessionRecording] Request body redacted`
- **AND** the recorded `responseBody` is `[SessionRecording] Response body redacted`

#### Scenario: The default scrubber redacts Mastercard 2-series numbers with and without spaces
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"pan":"2223003122003222"}` and its response body is `{"pan":"2223 0031 2200 3222"}`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `[SessionRecording] Request body redacted`
- **AND** the recorded `responseBody` is `[SessionRecording] Response body redacted`

#### Scenario: The default scrubber redacts 19-digit Visa numbers contiguous and grouped
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"pan":"4479667352342682672"}` and its response body is `{"pan":"4479 6673 5234 2682 672"}`
- **AND** a second request body is `{"pan":"4479-6673-5234-2682-672"}`
- **WHEN** both requests are recorded into replay
- **THEN** the first recorded `requestBody` is `[SessionRecording] Request body redacted`
- **AND** the first recorded `responseBody` is `[SessionRecording] Response body redacted`
- **AND** the second recorded `requestBody` is `[SessionRecording] Request body redacted`

#### Scenario: The default scrubber keeps a 19-digit Visa-prefixed number that fails Luhn
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"pan":"4479667352342682673"}`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `{"pan":"4479667352342682673"}`

#### Scenario: The default scrubber preserves host-deny and size-limit markers
- **GIVEN** body capture is enabled with no callback
- **AND** the app posts a JSON body to `https://auth.segment.io/v1/batch` and receives a response to another request on `https://api.example.com/large` declaring `Content-Length: 5000000`
- **WHEN** both requests are recorded into replay
- **THEN** the recorded `requestBody` for `https://auth.segment.io/v1/batch` is `auth.segment.io is in deny list`
- **AND** the recorded `responseBody` for `https://api.example.com/large` is `[SessionReplay] Body too large to record (> 1000000 bytes)`

#### Scenario: The default scrubber keeps timestamps and UUIDs
- **GIVEN** body capture is enabled with no callback
- **AND** a request body is `{"createdAt":1760000000008}` and its response body is `{"optionId":"a2086e30-2564-40d2-b260-074641cd3b89"}`
- **WHEN** the request is recorded into replay
- **THEN** the recorded `requestBody` is `{"createdAt":1760000000008}`
- **AND** the recorded `responseBody` is `{"optionId":"a2086e30-2564-40d2-b260-074641cd3b89"}`

#### Scenario: A callback replaces the default scrubber
- **GIVEN** body capture is enabled with a callback that parses each body as JSON, removes `password` and returns the record
- **AND** a request body is `{"author":"Ada","password":"secret"}`
- **WHEN** the request is recorded into replay
- **THEN** the callback receives `{"author":"Ada","password":"secret"}` without prior keyword redaction
- **AND** the recorded `requestBody` is `{"author":"Ada"}`
- **AND** the `auth` keyword heuristic does not redact `author` before or after the callback

#### Scenario: The callback receives the URL after credential and fragment removal
- **GIVEN** network capture is enabled with a callback that returns its input
- **WHEN** the app requests `https://ada:pw123@api.example.com/v1/items?page=2#frag-secret`
- **THEN** the callback input has the URL `https://api.example.com/v1/items?page=2`
- **AND** neither `pw123` nor `frag-secret` is present in the callback input or in the recorded item

#### Scenario: An own-ingestion request does not reach the callback
- **GIVEN** network, header and body capture are enabled on a hook that sees the SDK's own uploads, with a callback that returns its input
- **WHEN** the SDK uploads a batch or replay snapshot to its configured PostHog ingestion endpoint
- **THEN** no network request is recorded into replay for that upload
- **AND** the callback is not called for it

#### Scenario: A null result drops the record
- **GIVEN** network capture is enabled with a callback that returns null for URLs containing `/login` and returns other records unchanged
- **WHEN** the app requests `https://api.example.com/login` and then `https://api.example.com/items`
- **THEN** no network request is recorded into replay for `https://api.example.com/login`
- **AND** one network request is recorded into replay for `https://api.example.com/items`

#### Scenario: A throwing callback drops only that record
- **GIVEN** network capture is enabled with a callback that throws for `https://api.example.com/broken`
- **WHEN** the app requests `https://api.example.com/before`, `https://api.example.com/broken` and `https://api.example.com/after`
- **THEN** the first and third requests are recorded into replay
- **AND** nothing is recorded for the second
- **AND** all three requests complete for the app with no error from the SDK

#### Scenario: A wrapper SDK masks before the record leaves the capturing layer
- **GIVEN** a wrapper SDK captures a request in its managed runtime with a callback that removes `requestBody`
- **WHEN** the record is passed across the bridge to the native SDK to be queued
- **THEN** the payload passed across the bridge has no `requestBody`

#### Scenario: A slow masking callback on a multi-threaded native SDK does not delay the app response and re-checks gates on return
- **GIVEN** a multi-threaded native SDK with body capture enabled and a `maskCapturedNetworkRequest` callback that blocks on a per-request test gate
- **AND** request 1 (`https://api.example.com/slow-ok`) receives a `200` `1,000,000`-byte UTF-8 JSON response
- **WHEN** the app reads request 1 to EOF and closes the stream while gate 1 is held, then flushes before releasing gate 1
- **THEN** the app's `read()` and `close()` calls return without waiting for gate 1, and no item is delivered for `https://api.example.com/slow-ok` before gate 1 is released
- **WHEN** gate 1 is released and the SDK flushes
- **THEN** one `rrweb/network@1` item is delivered for `https://api.example.com/slow-ok` with its `responseBody`
- **WHEN** request 2 (`https://api.example.com/slow-payload-off`) receives a `200` JSON response body (`{"secret":"drop-me"}`) read to EOF and enters the callback blocked on gate 2 while session replay stays continuously active, a remote config update arrives setting `sessionRecording.networkPayloadCapture.recordBody` to `false` while gate 2 is held, gate 2 is released, and the SDK flushes
- **THEN** one `rrweb/network@1` item is delivered for `https://api.example.com/slow-payload-off` with its timing fields and no `responseBody`
- **WHEN** a remote config update re-enables `sessionRecording.networkPayloadCapture.recordBody` to `true`, request 3 (`https://api.example.com/slow-stopped`) enters the callback blocked on gate 3, `stopSessionRecording()` is called while gate 3 is held, gate 3 is released, and the SDK flushes
- **THEN** no `rrweb/network@1` item is delivered for `https://api.example.com/slow-stopped`
- **WHEN** `startSessionRecording()` restarts session replay, request 4 (`https://api.example.com/slow-restarted`) enters the callback blocked on gate 4, `stopSessionRecording()` and then `startSessionRecording()` are called while gate 4 is held, gate 4 is released, and the SDK flushes
- **THEN** no `rrweb/network@1` item is delivered for `https://api.example.com/slow-restarted`
- **WHEN** request 5 (`https://api.example.com/slow-after-restart`) receives a `200` JSON response body (`{"ok":true}`) read to EOF and enters the callback blocked on gate 5, gate 5 is released, and the SDK flushes
- **THEN** one `rrweb/network@1` item is delivered for `https://api.example.com/slow-after-restart` with `responseBody` equal to `{"ok":true}`

#### Scenario: Pending post-copy queue drops record-count overflow requests without blocking the app
- **GIVEN** a multi-threaded native SDK with body capture enabled and a `maskCapturedNetworkRequest` callback blocked on a test gate
- **WHEN** the app completes `33` eligible requests with small JSON responses while request 1 is blocked inside `maskCapturedNetworkRequest`
- **THEN** all `33` app requests complete without waiting for the callback
- **WHEN** the test gate is released and the SDK flushes
- **THEN** at most `32` requests (request 1 plus up to `31` waiting) are delivered, and the overflow request(s) past the `32`-record cap are dropped

#### Scenario: Pending post-copy queue drops byte-cap overflow requests without blocking the app
- **GIVEN** a multi-threaded native SDK with body capture enabled and a `maskCapturedNetworkRequest` callback blocked on a test gate
- **WHEN** the app completes `17` eligible requests each with a `1,000,000`-byte UTF-8 JSON response while request 1 is blocked inside `maskCapturedNetworkRequest`
- **THEN** all `17` app requests complete without waiting for the callback
- **WHEN** the test gate is released and the SDK flushes
- **THEN** at most `16` requests (request 1 plus up to `15` waiting, totaling at most `16,000,000` copied body bytes) are delivered, and the overflow request(s) past the byte cap are dropped
- **AND** each overflow request is dropped whole, with no timing-only `rrweb/network@1` item delivered for it

#### Scenario: Copied body bytes stay reserved until the replay record is written to disk
- **GIVEN** a multi-threaded native SDK with body capture enabled, no `maskCapturedNetworkRequest` callback, and the replay queue's disk write blocked on a test gate
- **WHEN** the app completes `17` eligible requests each with a `1,000,000`-byte UTF-8 JSON response, and post-copy processing finishes for every record that was admitted
- **THEN** all `17` app requests complete without waiting for the replay queue
- **AND** at most `16` records (totaling at most `16,000,000` copied body bytes) were admitted, and the overflow request(s) were dropped even though post-copy had already finished for the admitted ones
- **WHEN** the test gate is released so the replay queue writes the pending records to disk, the app completes `16` further eligible requests each with a `1,000,000`-byte UTF-8 JSON response, and the SDK flushes
- **THEN** the `16` further requests are admitted and delivered, because the written records released their reserved bytes

#### Scenario: Records with no copied body use the separate timing-only cap
- **GIVEN** a multi-threaded native SDK with header capture enabled, body capture disabled, and a `maskCapturedNetworkRequest` callback blocked on a test gate
- **WHEN** the app completes `33` eligible requests with no recorded body while request 1 is blocked inside `maskCapturedNetworkRequest`
- **THEN** all `33` app requests complete without waiting for the callback
- **WHEN** the test gate is released and the SDK flushes
- **THEN** all `33` requests are delivered, because a record with no copied body counts against the `1,024`-record timing-only cap rather than the `32`-record cap, and reserves `0` bytes against the byte cap

#### Scenario: A single-threaded runtime defers masking to a later event-loop task after read and close return
- **GIVEN** a single-threaded JavaScript or Dart runtime with body capture enabled and a `maskCapturedNetworkRequest` callback that appends `"callback"` to an event log
- **WHEN** the app reads a `200` JSON response to EOF (appending `"read-eof"`), closes it (appending `"close"`), and logs `"await-resume"` on the microtask turn immediately following response delivery
- **THEN** `"read-eof"`, `"close"` and `"await-resume"` all appear in the event log before `"callback"`
- **WHEN** the deferred event-loop task completes and the SDK flushes
- **THEN** one `rrweb/network@1` item is delivered for the request

