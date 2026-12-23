## 1. Decisions

- [x] 1.1 Get the user's call on D1 to D12 in `design.md` (plus Q1 streamed response emission timing and Q2 stacking on `PostHog/sdk-specs#319`)
- [x] 1.2 Rewrite each placeholder in the delta to match, remove the "first draft" paragraph from `proposal.md`, and stack onto `feat/replay-network-timing-mobile` (`#319`)

## 2. Spec delta

- [x] 2.1 Draft "Mobile replay header and body capture is opt-in"
- [x] 2.2 Draft "Mobile replay redacts sensitive headers"
- [x] 2.3 Draft "Mobile replay records only bodies it can read without affecting the app" (including deterministic precedence, UTF-8/Content-Encoding handling, `Content-Length: 0` immediate emission, body-end emission holding, partial-read discard, and unread-stream omission)
- [x] 2.4 Draft "Mobile replay bounds the size of a recorded body"
- [x] 2.5 Draft "Mobile replay network masking callback" (with `posthog-js` card-prefix/Luhn and SSN-boundary rules, case-insensitive default scrubber keywords, and cross-references to `session-replay-network-timing`'s "Recorded URL" and "Own ingestion requests")
- [x] 2.6 Deduplicate "Mobile replay strips credentials from recorded URLs" and "Mobile replay does not record its own ingestion requests" against `session-replay-network-timing` (`#319`), and add a `MODIFIED` delta for `session-replay-network-timing` ("Network timing wire format")
- [x] 2.7 Draft "Mobile replay network records use the browser field names"
- [x] 2.8 Cite `posthog-js` `origin/main` with `file:line` and a covering test for each requirement, or say it is new mobile behavior
- [x] 2.9 Run the cited `posthog-js` browser test files at the initial `474856df4` baseline (4 files, 630 tests) and verify diff against `8307c0dbc`
- [x] 2.10 Re-check every citation against `posthog-js` `origin/main` `8307c0dbc` and `PostHog/posthog` `origin/master` `91bf421c399` (updating D6 and the spec to case-insensitive scrubber keyword matching and refreshing player paths)
- [x] 2.11 Confirm the production Kafka / ingestion message limit for replay accepts a request with two bodies at the limit: confirmed via `PostHog/posthog-ios#1190` with the replay team (PostHog Cloud `capture-replay` decompressed/Kafka limit is 64 MB inside `/s`'s 25 MB HTTP wire limit; self-hosted defaults to 1,000,000 decompressed bytes, which even a single 1,000,000-byte body plus JSON envelope exceeds; native queues cap batches at 0.9 MiB and send single oversized snapshots alone, dropping on HTTP 413)
- [x] 2.12 Refresh `proposal.md` Impact notes (`posthog-flutter` `6.5.0+` timing shipped, `posthog-react-native` Android timing `#6313` open in review, `posthog-android` `PostHogSessionReplayConfig`, `posthog-ios` opt-in `PostHogURLSessionDelegate` + forwarding hooks, `posthog-kmp` included)
- [x] 2.13 Draft "React Native captures network headers and bodies in JavaScript" (including JS ownership when `maskCapturedNetworkRequest` is supplied)

## 3. Validation and archive

- [x] 3.1 Run `openspec validate add-mobile-replay-network-headers-bodies --strict --no-interactive`
- [x] 3.2 At archive, sync the deltas into `openspec/specs/session-replay-privacy/spec.md` and `openspec/specs/session-replay-network-timing/spec.md`, hand edit `session-replay-privacy` Behavior items 9 and 10, Public signature(s), Lifecycle behavior, and Interactions, and update cross-references in `session-replay-network-timing`, `reset` and `remote-config`
- [x] 3.3 Run `openspec validate --specs --strict --no-interactive` (including under CI-pinned `@fission-ai/openspec@1.4.1`)
- [x] 3.4 Archive the change under `openspec/changes/archive/2026-12-22-add-mobile-replay-network-headers-bodies/`
