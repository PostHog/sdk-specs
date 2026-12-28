# posthog-js — SDK Compliance

**Repo:** [PostHog/posthog-js](https://github.com/PostHog/posthog-js)
**Audited commit:** `50475c91bd3722a67a568717426662e8b92ebae4` ([commit](https://github.com/PostHog/posthog-js/commit/50475c91bd3722a67a568717426662e8b92ebae4)) — re-audited on 2026-12-07 (targeted scope, see below; package `posthog-js` 1.457.11, `@posthog/mcp` 1.13.0); rows outside that scope carry forward from 2026-11-16 at `6b5843e0`
**Audited against sdk-specs commit:** `14daf5c` (2026-12-07 rows); `6968122` (carried-forward rows)
**Summary:** 27 ✅ · 21 🟡 · 12 ❌ · 12 ➖ · 0 ❓ (72 rows; 2026-11-16 at `6b5843e0` scored 26/21/12/10/0 on 69 rows)

## 2026-12-07 re-audit

**Why this SDK:** rotation priority 3 and the previous run's queued #3. It is the right SDK to
score **Session Replay Trigger Groups** first — the V2 trigger spec was written from the browser
implementation, so posthog-js sets the reading every other client SDK is then measured against —
and three of the cycle's larger spec deltas land on it: `session-replay-privacy` (+389 lines),
`mcp-analytics` (+248) and `surveys` (+160). Code moved under it: `6b5843e0` → `50475c91`.

**Scope.** The three rows new to this file — **Session Replay Trigger Groups**, **Get Remote Config
Payload** and **Flag Rules V2 Local Evaluation** — plus Session Replay Privacy, Surveys, MCP
Analytics and Event Batcher, the rows this cycle's delta lands on. Every other row carries forward
and says so.

**One row moves and it is the new one.** Session Replay Trigger Groups scores ✅ on a first read.
The three rows re-checked against their deltas all keep their status, but two of them improved
materially under it: `@posthog/mcp` went 1.2.2 → 1.13.0 and closed three of [n37]'s four gaps, and
Surveys implements all three of this cycle's new requirements while keeping the three older gaps
that hold the row at 🟡.

**2026-11-16 targeted re-audit.** Scope this run: every row the sdk-specs delta `e08cbc0`→`6968122`
lands on (Capture, the flag getters, On Feature Flags, Feature Flag Called Tracker, Remote Config,
MCP Analytics, Tracing Headers) plus the five rows that take the matrix from 64 to 69 contracts
(Emails, AI Datasets, AI Scorers, Offline Evaluations, Experiment Exposure). Rows outside that set
carry forward from 2026-10-05 and, where that audit itself carried them, from 2026-08-10; their
notes say so. Two rows moved within their status and one note was largely rewritten — see [n2] and
[n37] — but no row changed status this run.

**2026-12-01 spec change, not re-audited:** `capture` now has **Events omit the properties PostHog does not store** (change `stop-sending-dropped-event-properties`), whose note says when SDK releases ship. This SDK must stop adding `$active_feature_flags` and `$feature_flag_payloads` on every event (`_rebuildEventProperties`, `packages/browser-common/src/feature-flags.ts:769-796` at `4d7ccd3be`); `$feature_flag_payload`, `$feature_flag_bootstrapped_payload` and `$feature_flag_original_payload` on `$feature_flag_called` (`feature-flags.ts:1716`, `:1720`, `:1752`); and `$surveys_activated`, which the persistence policy exposes on events (`packages/browser/src/persistence-key-policy.ts:163`). The product tour keys, `$active_feature_flags` and `$feature_flag_payloads` are already `hidden` by name (`persistence-key-policy.ts:133`, `:149`, `:152`, `:166-167`), which also drops a value the caller registers under that name, so the next audit checks that posthog-js keeps its own state under keys a caller does not register. The empty-variant requirement for `$active_feature_flags` is removed.

**2026-09-28 contract correction (retained):** The n31 body-scrubbing finding was withdrawn against the clarified replay privacy contract. This run re-verified that row directly against the new `Browser replay network body scrubber replacement` requirement (sdk-specs PR [#79](https://github.com/PostHog/sdk-specs/pull/79)) and the ✅ stands on fresh evidence — see [n31].

**2026-10-05 re-audit:** The monorepo advanced **676 commits** (`34a34f3d` → `6538babc`). This run did not re-verify all 59 pre-existing rows from scratch; it targeted the rows this cycle's sdk-specs delta lands on — Session Replay Privacy ([n31], PR [#79](https://github.com/PostHog/sdk-specs/pull/79)) and Logs ([n33], PR [#91](https://github.com/PostHog/sdk-specs/pull/91)) — and audited the five contracts missing from the previous 59-row matrix for the first time, three of which are real client-side or add-on audits: **Exception Event Metadata** ([n35]), **Session Replay Debug Properties** ([n36]), and **MCP Analytics** ([n37], the `@posthog/mcp` package the new spec names for this SDK). Rows carried forward unchanged from 2026-08-10 are marked as such in their notes where this run did not re-inspect them.

Note on repo layout: this is a pnpm monorepo. The npm package `posthog-js` (the web/browser SDK under audit) lives at `packages/browser/src/`, sharing primitives with `packages/browser-common/src/` and the shared `packages/core/src/` (the latter also backs the Node/React Native SDKs). Confirmed this run: the browser `PostHog` class (`packages/browser/src/posthog-core.ts:403`, `class PostHog implements PostHogInterface`) does **not** extend `PostHogCore`/`PostHogCoreStateless` from `@posthog/core` — it is a structurally separate implementation. Several methods that exist on `PostHogCore` (used by Node and by `packages/react-native`/`packages/web`) are therefore genuinely absent from the browser class, not merely hidden — this was independently re-confirmed by exhaustive grep across `packages/browser/src` and `packages/browser-common/src` for every gap noted below. The local clone is a depth-1 shallow clone (no history prior to HEAD), so this audit is based entirely on direct inspection of the current tree, not a diff against the prior audited commit.

**Delta rows re-verified and still ✅ this run.** Four of this cycle's flag changes land on rows that
pass on fresh evidence. *Empty variant reads as disabled* ([#193](https://github.com/PostHog/sdk-specs/pull/193)):
the browser's `getFeatureFlagResult` builds `enabled: !!flagValue, variant: typeof flagValue === 'string' ? flagValue : undefined`
(`packages/browser-common/src/feature-flags.ts:1565-1570`), so `""` reads `enabled: false, variant: ""`,
and `isFeatureEnabled` returns `false` for it (`:1699-1709`). The spec's "Known gap" for this rule names
`@posthog/core` and react-native, which share `getEnabledFromValue` (`packages/core/src/featureFlagUtils.ts:161-163`,
`typeof value === 'string' ? true : value`) — the browser class does not. *Empty variant is left out of the
flags a listener receives* ([#193](https://github.com/PostHog/sdk-specs/pull/193)): `_prepareFeatureFlagsForCallbacks`
filters on truthiness (`:2032-2049`). *Failed remote flag details are not evaluated results* and the bulk
variants ([#211](https://github.com/PostHog/sdk-specs/pull/211)): `filterFailedFlagValues` and
`withoutFailedDetails` (`:127-150`) strip `failed: true` records from values, payloads, `$active_feature_flags`
and the merge path, and `getFeatureFlagResult` reads `undefined` for a failed key (`:1428-1430`). *Failed direct
getter evaluations report `evaluation_failed`* ([#211](https://github.com/PostHog/sdk-specs/pull/211)): the
`$feature_flag_called` builder distinguishes a failed record from a missing one (`:1491-1495`). Rows 13 and 14
stay ❌ for the unrelated reason that the browser class exposes no bulk map getter at all.

| # | Contract | Status | Note |
|---|----------|--------|------|
| 1 | Alias | 🟡 | [n1] |
| 2 | Capture | 🟡 | [n2] |
| 3 | Capture Exception | ✅ | |
| 4 | Create Person Profile | ✅ | |
| 5 | Debug | ✅ | |
| 6 | Exception Steps | ❌ | [n3] |
| 7 | Flush | ❌ | [n4] |
| 8 | Get Anonymous ID | ❌ | [n5] |
| 9 | Get Distinct ID | ✅ | |
| 10 | Get Feature Flag | ✅ | |
| 11 | Get Feature Flag Payload | 🟡 | [n6] |
| 12 | Get Feature Flag Result | ✅ | |
| 13 | Get Feature Flags | ❌ | [n7] |
| 14 | Get Feature Flags And Payloads | ❌ | [n8] |
| 15 | Get Session ID | 🟡 | [n9] |
| 16 | Group | ❌ | [n10] |
| 17 | Group Identify | ❌ | [n11] |
| 18 | Identify | ✅ | |
| 19 | Is Feature Enabled | ✅ | |
| 20 | Is Opt Out | ✅ | |
| 21 | Is Session Replay Active | ✅ | |
| 22 | On Feature Flags | ✅ | |
| 23 | Opt In | 🟡 | [n12] |
| 24 | Register | ✅ | |
| 25 | Reload Feature Flags | 🟡 | [n13] |
| 26 | Reset | ✅ | |
| 27 | Reset Group Properties For Flags | 🟡 | [n14] |
| 28 | Reset Person Properties For Flags | ✅ | |
| 29 | Screen | ❌ | [n15] |
| 30 | Set Group Properties For Flags | ✅ | |
| 31 | Set Person Properties | ✅ | |
| 32 | Set Person Properties For Flags | ✅ | |
| 33 | Setup | ✅ | |
| 34 | Shutdown | 🟡 | [n16] |
| 35 | Start Session Recording | 🟡 | [n17] |
| 36 | Stop Session Recording | ✅ | |
| 37 | Unregister | ✅ | |
| 38 | Application Lifecycle | ➖ | [n18] |
| 39 | Autocapture | 🟡 | [n19] |
| 40 | Before Send Hook | ❌ | [n20] |
| 41 | Consent Gating | 🟡 | [n21] |
| 42 | Device ID Generator | ✅ | |
| 43 | Event Batcher | ❌ | [n22] |
| 44 | Feature Flag Cache | ✅ | |
| 45 | Feature Flag Called Tracker | ✅ | |
| 46 | Flag Definition Loader | ➖ | [n23] |
| 47 | HTTP Client | ❌ | [n24] |
| 48 | Local Feature Flag Evaluator | ➖ | [n25] |
| 49 | Persistent Storage | 🟡 | [n26] |
| 50 | Remote Config | 🟡 | [n27] |
| 51 | Retry Queue | 🟡 | [n28] |
| 52 | Session Manager | 🟡 | [n29] |
| 53 | Session Replay Ingestion Controls | 🟡 | [n30] |
| 54 | Session Replay Privacy | ✅ | [n31] |
| 55 | Surveys | 🟡 | [n32] |
| 56 | Logs | 🟡 | [n33] |
| 57 | Traces | ❌ | [n34] |
| 58 | Tracing Headers | ✅ | |
| 59 | Bootstrap | ✅ | |
| 60 | Capture AI | ➖ | spec `Applicability` is `server` ("currently implemented by posthog-python and posthog-node"): `capture_ai` routes an `$ai_*` event to PostHog's dedicated AI ingestion endpoint, a server-side concern. The browser SDK under audit captures no `$ai_*` event and has no AI route; the monorepo's `packages/ai` (`@posthog/ai`) is a server-side package that builds on the Node client and is covered by [posthog-node.md](posthog-node.md), not by this row |
| 61 | Evaluate Flags | ➖ | spec `Applicability` is `server` and says so explicitly: "This capability applies to server SDKs. Client-side `isFeatureEnabled(...)` methods that read ambient cached flag state remain governed by the `is-feature-enabled` capability and are not replaced by this server-request snapshot API." The browser SDK has no `evaluateFlags`/`FeatureFlagEvaluations` surface (grep across `packages/browser/src`: zero matches) and is correctly scored under rows 19, 10, and 44 instead |
| 62 | Exception Event Metadata | 🟡 | [n35] |
| 63 | Session Replay Debug Properties | 🟡 | [n36] |
| 64 | MCP Analytics | 🟡 | [n37] |
| 65 | Emails | ➖ | spec `Applicability` is `server`. The browser SDK sends no transactional email and holds no secret key; the monorepo's implementation is `packages/node/src/emails/` on the Node client and is scored in [posthog-node.md](posthog-node.md) |
| 66 | AI Datasets | ➖ | spec `Applicability` is `server` (personal-API-key management API); no surface in `packages/browser/src` or `packages/browser-common/src` |
| 67 | AI Scorers | ➖ | spec `Applicability` is `server`; no surface in the browser packages |
| 68 | Offline Evaluations | ➖ | spec `Applicability` is `server`; no surface in the browser packages |
| 69 | Experiment Exposure | ➖ | `both`-scoped but conditioned on reading `/flags?v=4` records: "an SDK that does not read them sees config version 2 flags as legacy values and sends no direct exposure". The browser requests `/flags/?v=2` (`packages/browser-common/src/feature-flags.ts:1154`, `:1648`) and `$experiment_exposure` appears nowhere in `packages/browser*/src` — only in `packages/node/src`, scored in [posthog-node.md](posthog-node.md). Abstaining is conformant |
| 70 | Get Remote Config Payload | ➖ | "Server SDKs only. The request needs a secret key, which must never reach a client… A client SDK SHALL NOT expose it." The browser packages expose no such method: grep for `getRemoteConfigPayload` and for a `/remote_config` route across `packages/browser/src` and `packages/browser-common/src` returns nothing — the `remote_config` hits there are the client `/config` bootstrap, a different capability scored at row 44. Not exposing it is the conforming state |
| 71 | Session Replay Trigger Groups | ✅ |  |
| 72 | Flag Rules V2 Local Evaluation | ➖ | `internal behavior (server)` scope — "server SDKs that poll flag definitions and evaluate locally". The browser has no local evaluator and no definitions poller; it reads `/flags` |

## Notes

### n1 — Alias (🟡 Partial)
- **Spec requires:** `alias(alias, original?)` emits `$create_alias`; when a required identity is missing/invalid, the SDK records a validation warning and drops the call rather than sending a malformed event.
- **SDK currently:** `packages/browser/src/posthog-core.ts:3465-3488`. There is no runtime guard rejecting a missing/empty `alias` argument. If `alias` is `undefined`/`''` at call time, `alias === original` is false, so the code proceeds to `capture('$create_alias', { alias: undefined, distinct_id: original })` with no logged warning — enqueuing a malformed alias event. No test coverage exists for this path. (New finding this run — not in the prior audit, which marked this contract ✅.)
- **Backwards compatibility:** Backward-compatible — adding an emptiness/type guard with a logged warning only narrows an already-broken edge case; no documented behavior changes.
- **Remediation:** Add a guard in `alias()` that rejects an empty/non-string `alias` with a logged warning before calling `capture()`.

### n2 — Capture (🟡 Partial)
- **Spec requires:** `capture(event, properties?, options?)` validates a non-empty event-name string, merges caller properties over super/persisted properties, supports a per-call `distinct_id` override and `disable_geoip`/`send_feature_flags` options, batches by count (`flush_at`) as well as time, and never throws to the caller (including from a throwing `before_send` hook).
- **SDK currently:** Re-verified against current code — every prior-audit gap is still present verbatim. `capture()` (`packages/browser/src/posthog-core.ts:1365-1584`) checks `isUndefined(event_name) || !isString(event_name)` (line 1382); `isString` only checks `typeof`, so an empty string `''` still passes. `CaptureOptions` (`packages/types/src/capture.ts:54-127`) still has no `distinct_id`, `disable_geoip`, or `send_feature_flags` fields (confirmed via full read of the type and zero grep hits in `packages/browser/src`). `RequestQueue.enqueue()` (`request-queue.ts:28-34`) is still purely timer-based (`DEFAULT_FLUSH_INTERVAL_MS=3000ms`, clamped 250-5000ms) with no count threshold. `_runBeforeSend()` (`posthog-core.ts:4406-4451`) still calls `fn(beforeSendResult)` (line 4421) with no surrounding try/catch, and `capture` is still not in the `safewrapClass` allowlist (only `identify`, line 4509).
- **Backwards compatibility:** Backward-compatible — an empty-string-name check, a try/catch defensive wrapper, and additive `disable_geoip`/`send_feature_flags`/distinct-id-override options are all non-breaking additions.
- **New this run — `Set` property values serialize as `{}`.** sdk-specs [#215](https://github.com/PostHog/sdk-specs/pull/215) added "Capture serializes set-like and listed sequence property values as arrays": in JavaScript a `Set` SHALL serialize as a JSON array of its elements, and the SDK "MUST NOT serialize such a value as an empty object". The browser has no conversion step: event properties go to `JSON.stringify` through `encodePostData` (`packages/browser/src/request.ts:121`) with no set handling anywhere in `packages/browser/src`, `packages/browser-common/src`, or `packages/core/src` (grep for `instanceof Set` outside tests: zero hits), so `capture('Set Property', { tags: new Set(['a']) })` sends `"tags": {}`. The sibling rule from [#215](https://github.com/PostHog/sdk-specs/pull/215)'s companion requirement is met: a flag whose value is `""` is left out of `$active_feature_flags`, because `filterActiveFeatureFlags` keeps only truthy values (`packages/browser-common/src/feature-flags.ts:165-173`) — the spec's "Known gap" for that rule names `@posthog/core` and react-native, not the browser package.
- **Remediation:** Unchanged from prior audit: add event-name emptiness validation; wrap `capture()`'s property-enrichment/before_send steps in try/catch; consider count-based flush threshold and the missing per-call options. Additionally, convert `Set` values to arrays recursively during property serialization (JavaScript has no listed ordered sequence type in the spec's table, so `Set` is the whole fix).

### n3 — Exception Steps (❌ Fail)
- **Spec requires:** The buffer of recorded exception steps (`addExceptionStep`) SHALL persist across captures and across identity changes, rotating only by byte-budget eviction, and SHALL be cleared only on a clean launch or when the SDK is closed/shut down — explicitly NOT on capture (spec: "Attach semantics and buffer lifetime," scenario "Steps persist across captures": steps A,B,C → capture 1 carries `[A,B,C]` → record D → capture 2 carries `[A,B,C,D]`).
- **SDK currently:** `packages/browser/src/posthog-exceptions.ts:158-159` and `:165` — `this._exceptionStepsBuffer.clear()` is called both on successful `$exception` capture and on capture failure. This directly contradicts the spec's explicit persist-across-captures requirement: a second exception captured after the first will not carry any steps recorded before the first exception, failing the spec's own worked scenario. Buffer mechanics otherwise (FIFO, byte-budget eviction, oversized-single-step rejection, synchronous append, UTF-8 byte counting, not cleared by `reset()`/`identify()`) are correctly implemented in `packages/core/src/error-tracking/exception-steps.ts`. This is a newly-identified issue not covered by the prior audit (which rated this contract ✅ without deep inspection of buffer-clearing semantics).
- **Backwards compatibility:** Breaking (behaviorally) but safe to fix — removing the erroneous `.clear()` calls only makes MORE steps available on subsequent exceptions than before; no caller could be relying on the buffer being empty after a capture, since that contradicts the documented/intended contract. Classify as Backward-compatible to fix.
- **Remediation:** Remove the `.clear()` calls at `posthog-exceptions.ts:158-159,165`; only clear the buffer on `close()`/shutdown or fresh instance construction.

### n4 — Flush (❌ Fail)
- **Spec requires:** A public `flush(): Promise<void>` that drains the outgoing event queue on demand, no-ops on an empty queue, and is retry-safe.
- **SDK currently:** Re-confirmed: `packages/types/src/posthog.ts` (the full public interface, ~729 lines) has no `flush` entry. `grep -n "flush("` across `packages/browser/src`/`packages/browser-common/src` matches only private/internal `_flush()` methods on `RetryQueue`/`heatmaps.ts`, and unrelated sub-client flushes (`this.logs?.flushLogs`, `this.metrics?.flush`). `shutdown()` (see n16) exists now but is a one-way teardown, not a repeatable drain-and-continue `flush()`.
- **Backwards compatibility:** Backward-compatible — no existing symbol occupies `flush` on `PostHog`; purely additive.
- **Remediation:** Add a public `flush(): Promise<void>` that force-drains `_requestQueue`/`_retryQueue` without disposing subsystems.

### n5 — Get Anonymous ID (❌ Fail)
- **Spec requires:** A public accessor (canonically `getAnonymousId()`) returning the device/anonymous-scoped identity independent of the current `distinct_id`, stable across `identify()`.
- **SDK currently:** Re-confirmed via exhaustive grep: zero matches for `getAnonymousId`/`get_anonymous_id`/`anonymousId` in `packages/browser/src` or `packages/browser-common/src`. `packages/core/src/posthog-core.ts:306` does implement `getAnonymousId()` (backs Node/RN via `PostHogCore`), but the browser class does not extend that class (confirmed this run — see repo-layout note), so this is not inherited. Browser only tracks `$device_id` internally, never exposed as a documented getter.
- **Backwards compatibility:** Backward-compatible — purely additive.
- **Remediation:** Expose `getAnonymousId(): string` on the browser `PostHog` class returning the persisted `$device_id`.

### n6 — Get Feature Flag Payload (🟡 Partial)
- **Spec requires:** A stable, canonical `getFeatureFlagPayload(key)` API.
- **SDK currently:** Unchanged from prior audit. `packages/browser/src/posthog-featureflags.ts:815-824` still marked `@deprecated` ("This method will be removed in a future version"), also deprecated at the `posthog-core.ts:2073-2074` delegate. Behaviorally correct (returns payload, `undefined` for unknown keys, no `$feature_flag_called` emission).
- **Backwards compatibility:** Backward-compatible — behavior already matches spec; fix is to not remove/un-deprecate it.
- **Remediation:** Unchanged: reconsider deprecation for cross-SDK parity or coordinate deprecation across all SDKs and update the canonical spec in lockstep.

### n7 — Get Feature Flags (❌ Fail)
- **Spec requires:** A bulk getter `getFeatureFlags(): Record<string, boolean | string> | undefined`.
- **SDK currently:** Re-confirmed: no `getFeatureFlags()` (bare, no-key) exists in `packages/browser/src` or `packages/browser-common/src`. `getAllFeatureFlags(): FeatureFlagResult[]` (`posthog-featureflags.ts:487-499`, delegate `posthog-core.ts:2120-2121`) remains the only bulk API, returning an array of `{key,enabled,variant,payload}` objects (different shape, includes payloads). `getFeatureFlags()` does exist on `PostHogCore` (`packages/core/src/posthog-core.ts:1131`), used by react-native/web packages, but not inherited by browser's `PostHog` class.
- **Backwards compatibility:** Backward-compatible — additive.
- **Remediation:** Unchanged: add `getFeatureFlags(): Record<string,boolean|string> | undefined` derived from internal `getFlagVariants()`.

### n8 — Get Feature Flags And Payloads (❌ Fail)
- **Spec requires:** A bulk getter returning `{ flags, payloads }`.
- **SDK currently:** Re-confirmed: zero matches for `getFeatureFlagsAndPayloads` in `packages/browser/src`/`packages/browser-common/src`. Exists only on `PostHogCore`/`PostHogCoreStateless` (`packages/core/src/posthog-core.ts:1170`, `posthog-core-stateless.ts:899/926/936`), not reachable from browser.
- **Backwards compatibility:** Backward-compatible — additive, buildable from existing internal `getFlagVariants()`/`getFlagPayloads()`.
- **Remediation:** Unchanged.

### n9 — Get Session ID (🟡 Partial)
- **Spec requires:** A getter returning the active session id, remaining stable within idle timeout, rotating after idle timeout or max session length.
- **SDK currently:** Re-confirmed unchanged: `get_session_id()` (`packages/browser/src/posthog-core.ts:3380`) always calls `checkAndGetSessionAndWindowId(true)` (readOnly). In `sessionid.ts`, idle-rotation is unconditionally skipped when `readOnly=true` (confirmed via property test `sessionid.property.test.ts:134`); max-session-length rotation is not gated on `readOnly` and still works via this getter (confirmed via `sessionid.property.test.ts:161-183`). A background `setTimeout`-armed idle timer set at construction can still eventually null the session even under pure read-only polling, but that's a passive background mechanism rather than something driven by `get_session_id()` itself.
- **Backwards compatibility:** Needs deprecation path — forcing idle-bookkeeping on every getter call would change observed stability for passive/read-only pollers.
- **Remediation:** Unchanged: document read-only semantics explicitly, or add an opt-in activity-updating variant.

### n10 — Group (❌ Fail)
- **Spec requires:** `group(groupType, groupKey, properties?)` should no-op for disabled SDKs, opted-out users, or `person_profiles: 'never'` clients, in addition to validating type/key presence.
- **SDK currently:** Re-confirmed via direct read of `packages/browser/src/posthog-core.ts:2936-2975` — `group()` still has no `_requirePersonProcessing`/opt-out guard at all (contrast with `identify`, `alias`, `createPersonProfile`, `setGroupPropertiesForFlags`, all of which guard). `this.register({ $groups: {...} })` unconditionally mutates in-memory persistence state regardless of `person_profiles: 'never'` or opt-out; only the downstream `capture(EVENT_GROUPIDENTIFY, ...)` call is gated indirectly via `is_capturing()`. Upgraded from 🟡 Partial (prior audit) to ❌ Fail this run: the missing guard is a complete absence of a documented gating mechanism present on every structurally similar method, not a partial implementation.
- **Backwards compatibility:** Backward-compatible — adding the guard only narrows behavior in the `never`/opted-out edge case.
- **Remediation:** Add `_requirePersonProcessing('posthog.group')` guard at the top of `group()`.

### n11 — Group Identify (❌ Fail)
- **Spec requires:** A standalone `groupIdentify(groupType, groupKey, groupProperties?, options?)` public method that emits `$groupidentify` without necessarily mutating ambient `$groups` membership.
- **SDK currently:** Re-confirmed: no standalone `groupIdentify` exists on the browser `PostHog` class or in `packages/browser-common`; `$groupidentify` is only reachable via `group()`'s internal, unguarded `capture(EVENT_GROUPIDENTIFY, ...)` call. `packages/core/src/posthog-core.ts:536-551` implements a correctly-guarded standalone `groupIdentify()` (used by Node/RN only, not inherited by browser).
- **Backwards compatibility:** Backward-compatible — additive.
- **Remediation:** Add a standalone, guarded `groupIdentify()` method on the browser `PostHog` class.

### n12 — Opt In (🟡 Partial)
- **Spec requires:** Opt-out/opt-in persist across restarts, gate future capture, and support clearing local persistence on opt-out when configured.
- **SDK currently:** `optOut`/`optIn` (`packages/browser/src/posthog-core.ts` ~L4071-4182) correctly persist via `consent.optInOut(...)` and gate future capture via `is_capturing()`; integrations restart correctly on opt-in. New finding this run: `opt_out_capturing()` (line 4148) takes no parameters at all — no options object, no data-clearing flag anywhere in `posthog-core.ts`/`consent.ts`/`types.ts`. The only adjacent knob, `opt_out_persistence_by_default`, only prevents *future* writes; it does not wipe existing identity/super-properties. This fully fails the spec's "opt-out can clear local persistence when configured" scenario. `reset()` does correctly clear the stored consent key with a documented footgun warning (`RESET_CONSENT_WARN`).
- **Backwards compatibility:** Backward-compatible — adding an opt-in `clear_data`-style parameter to `optOut()` is additive.
- **Remediation:** Add an optional data-clearing parameter/config to `opt_out_capturing()` that wipes identity/super-property persistence when set.

### n13 — Reload Feature Flags (🟡 Partial)
- **Spec requires:** Per the spec's "Surface variants" table, `posthog-js core / browser: reloadFeatureFlags(options?: { cb?: (err?, flags?) => void }): void`.
- **SDK currently:** New finding this run: the actual signature is zero-parameter — `reloadFeatureFlags(): void { this.featureFlags?.reloadFeatureFlags() }` (`posthog-core.ts:2174-2176`, `posthog-featureflags.ts:557`). No callback support exists; callers must use `onFeatureFlags` instead. All behavioral requirements (debounced, single-in-flight with one queued pending reload via `_requestInFlight`/`_additionalReloadRequested`, identity/groups/properties included in the request, cache preserved on failure, listeners fired on success) are correctly implemented and verified.
- **Backwards compatibility:** Backward-compatible — adding an optional `cb` parameter is additive.
- **Remediation:** Add the optional `{ cb }` parameter for spec/documentation parity, or update the spec's surface-variant table if the callback was intentionally dropped in favor of `onFeatureFlags`.

### n14 — Reset Group Properties For Flags (🟡 Partial)
- **Spec requires:** Canonical signature `resetGroupPropertiesForFlags(groupType?, reloadFeatureFlags?)`, guarded the same way as its sibling `setGroupPropertiesForFlags`.
- **SDK currently:** New finding this run: `packages/browser/src/posthog-core.ts:3093-3097` — `resetGroupPropertiesForFlags(group_type?)` has no `_requirePersonProcessing` guard (asymmetric with `setGroupPropertiesForFlags` immediately above it at lines 3074-3079, which is guarded) and takes no `reloadFeatureFlags` parameter — clearing the cache never triggers an automatic reload; callers must reload manually.
- **Backwards compatibility:** Backward-compatible — adding the guard and an additive optional parameter are non-breaking.
- **Remediation:** Add the `_requirePersonProcessing` guard and an optional `reloadFeatureFlags` parameter (default `true`) mirroring `setGroupPropertiesForFlags`.

### n15 — Screen (❌ Fail)
- **Spec requires:** A public `screen(name, properties?, options?)` method capturing a `$screen` event with `$screen_name`, applicable to `client` SDKs generally (spec's surface-variants table lists react-native/iOS/Android/Unity but does not exclude web).
- **SDK currently:** Re-confirmed: no method named `screen` exists anywhere in `packages/browser/src` or `packages/browser-common/src` (exhaustive grep, excluding unrelated `window.screen` viewport references). Only `$pageview` autocapture exists, a structurally different, automatic, non-caller-named concept. Notably, `packages/react-native/src/posthog-rn.ts:1444-1489` **does** implement a fully spec-compliant `screen()` (verified this run) — confirming the capability is a deliberate, implemented pattern elsewhere in the same monorepo, just not ported to browser.
- **Backwards compatibility:** Backward-compatible — adding `screen()` as a thin wrapper around `capture('$screen', {$screen_name: name, ...})` is purely additive.
- **Remediation:** Unchanged: add a `screen()` method for parity with mobile/RN SDKs and SPA route-as-screen use cases.

### n16 — Shutdown (🟡 Partial)
- **Spec requires:** `shutdown()` flushes pending events and stops accepting new work; post-shutdown captures should not be silently enqueued; delivery failures during the shutdown flush should be recorded.
- **SDK currently:** Re-verified. `shutdown()` (`posthog-core.ts:3258-3276`) still never resets `__loaded` to `false` (exhaustive grep of all `__loaded` write sites shows it's only ever set at construction/init, lines 534/669) — `capture()`'s guard (line 1372: `if (!this.__loaded || ...)`) still passes after `shutdown()`, so post-shutdown captures are still silently enqueued, directly contradicting the spec. `_requestQueue.unload()`/`_retryQueue.unload()` (`request-queue.ts:36-49`, `retry-queue.ts:163-196`) still hard-code `transport: 'sendBeacon'` for the final drain, which returns only a boolean success-to-queue indicator with no delivery-failure warning path. Both prior-audit gaps confirmed unchanged. (The headline structural fact that `shutdown()` exists at all is unchanged from the prior audit too — it was already present in that audit, added via PR #4053 for parity with posthog-node; no regression, no fix.)
- **Backwards compatibility:** Needs deprecation path for flipping `__loaded`/pausing the queue post-shutdown — some callers may depend on capture-after-shutdown not throwing. Unknown/architecturally constrained for the sendBeacon delivery-visibility gap.
- **Remediation:** Unchanged: set `__loaded = false` (or an equivalent flag) at the end of `shutdown()`.

### n17 — Start Session Recording (🟡 Partial)
- **Spec requires:** `startSessionRecording(override?)` activates recording idempotently, respecting opt-out, with override behavior applying only to the next attempt.
- **SDK currently:** Re-confirmed unchanged. `posthog-core.ts:3594-3627` — override side effects (`overrideSampling`/`overrideLinkedFlag`/`overrideTrigger`, plus a `sessionManager?.checkAndGetSessionAndWindowId()` call) run unconditionally before the opt-out-gated final decision (`_isRecordingEnabled`, `session-recording.ts:114-119`) executes via `set_config`. The JSDoc at line 3592 (`true` shorthand sets only `sampling`+`linked_flag`) is still stale — the code at lines 3597-3603 actually sets all four override flags including `url_trigger`/`event_trigger`. Idempotency and the final opt-out gate are correctly implemented.
- **Backwards compatibility:** Backward-compatible.
- **Remediation:** Unchanged: gate override-persistence writes behind the same opt-out check; fix the stale JSDoc.

### n18 — Application Lifecycle (➖ N/A)
- **Justification:** Re-confirmed via exhaustive search (`"Application Installed/Updated/Opened/Backgrounded"`, lifecycle-event sweep) across `packages/browser/src`, `packages/browser-common/src`, `packages/core/src` — zero relevant matches. This spec targets mobile/native install/update/open/background lifecycle events with persisted version markers, a concept with no meaningful web analogue. Confirmed unaffected by this cycle's changes.

### n19 — Autocapture (🟡 Partial)
- **Spec requires:** Configurable knobs (`customLabelProp`/`maxElementsCaptured`/`propsToCapture`), screen-name context on captured events, sensitive-data redaction, debounce for high-frequency inputs.
- **SDK currently:** Re-confirmed unchanged. `customLabelProp`/`maxElementsCaptured`/`propsToCapture` still absent from browser's `AutocaptureConfig` (`packages/types/src/posthog-config.ts:26-102`) — these exist only in `packages/react-native`. `$screen_name` still never emitted on `$autocapture` events (zero grep hits in browser/browser-common); browser substitutes generic `$current_url`/`$pathname`. No explicit debounce mechanism exists, though this is largely moot in practice since listeners are on `submit`/`change`/`click`/`copy`/`cut` (not `input`), so native `change` semantics naturally avoid high-frequency firing for sliders specifically. Sensitive-field exclusion and `$elements_chain` construction remain solid.
- **Backwards compatibility:** Backward-compatible — additive config knobs and properties.
- **Remediation:** Unchanged: add the missing config knobs; consider a `$screen_name`/`$pathname`-derived property for cross-SDK parity.

### n20 — Before Send Hook (❌ Fail)
- **Spec requires:** `before_send` hook execution must never crash the caller; a throwing hook should be caught, logged, and the pipeline should keep the last good event.
- **SDK currently:** Re-confirmed unchanged and upgraded from 🟡 Partial (prior audit) to ❌ Fail this run: `_runBeforeSend()` (`packages/browser/src/posthog-core.ts:4406-4451`) still has no try/catch around `fn(beforeSendResult)` (line 4420/4421), and `capture` is still not in the `safewrapClass` allowlist (only `identify`, line 4509). Directly contrasted this run against `packages/core/src/posthog-core.ts:1724-1745` (js-core, used by Node/React Native), which DOES wrap each hook call in try/catch, keeps the last good result, and logs via `this._logger.error` — confirming this is a genuine, unmitigated, and asymmetric gap specific to the browser package (the equivalent safety net exists elsewhere in the same monorepo but isn't shared). Given the spec's explicit, unconditional "must never crash the caller" framing and a directly comparable working reference implementation sitting in the same repo, this is reclassified as a clean Fail rather than Partial.
- **Backwards compatibility:** Backward-compatible — wrapping the hook call in try/catch is purely additive defensive code.
- **Remediation:** Wrap each `fn(beforeSendResult)` call in `_runBeforeSend()` in try/catch, mirroring the js-core implementation.

### n21 — Consent Gating (🟡 Partial)
- **Spec requires:** Consent state changes gate capture and other side effects; drops should be logged/observable; consent restoration should be race-free.
- **SDK currently:** `ConsentManager.isOptedOut()` (`consent.ts:38-47`) correctly folds tri-state consent/DNT/cookieless modes, and `capture()` short-circuits correctly before any enqueue (`posthog-core.ts:1377-1379`). New findings this run: (1) the opted-out branch is a bare `return` with no `logger.warn`/debug message, unlike the adjacent `!__loaded` branch which does log — no drop reason is ever surfaced. (2) Gating is inconsistent beyond events: `identify()` still writes to persistence unconditionally regardless of opt-out; persistence writes are only opt-out-gated when `opt_out_persistence_by_default` is explicitly configured (default `false`). Consent restoration itself is synchronous and race-free.
- **Backwards compatibility:** Backward-compatible — adding a logged drop-reason is additive; tightening persistence gating by default would need a staged rollout (Needs deprecation path) since it changes default behavior for existing opted-out users' local state.
- **Remediation:** Log a debug/warn message when a capture is dropped due to opt-out; consider gating persistence writes on opt-out by default (behind a flag initially).

### n22 — Event Batcher (❌ Fail)
- **Spec requires:** Batching with both a count-based threshold (`flushAt`) and time-based threshold, a `maxBatchSize` cap, request-size awareness, and 413-specific shrink-and-retry.
- **SDK currently:** Re-confirmed unchanged in full: `RequestQueue.enqueue()` (`request-queue.ts:28-34`) has no count threshold, only the 3000ms (clamped 250-5000ms) timer; `_formatQueue()` (lines 93-108) still drains the entire queue as one request per batch key with no `maxBatchSize` cap; no 413-specific handling anywhere in `request-queue.ts`/`retry-queue.ts`/`request.ts`. The spec-compliant batching engine in `packages/core/src/posthog-core-stateless.ts` is confirmed (via grep for cross-references) never imported by `packages/browser`.
- **Backwards compatibility:** Needs deprecation path — changing request-shaping/timing could affect integrations depending on current behavior.
- **Remediation:** Unchanged: port batching logic from `posthog-core-stateless.ts`.

### n23 — Flag Definition Loader (➖ N/A)
- **Justification:** Re-confirmed via exhaustive grep for `personal_api_key`, `local_evaluation`, `flag_definition`, etc. across `packages/browser/src`, `packages/browser-common/src`, `packages/core/src` — zero matches (only unrelated test-fixture noise). No browser-safe way to hold a personal/project secret key; this capability exists only in `packages/node`, out of scope.

### n24 — HTTP Client (❌ Fail)
- **Spec requires:** Feature-flag evaluation requests retry transient transport failures and HTTP 502/504 with a bounded default retry and exponential backoff (300ms→600ms).
- **SDK currently:** Re-confirmed unchanged: `_callFlagsEndpoint` (`packages/browser/src/posthog-featureflags.ts:604-740`) makes exactly one `_send_request()` call (line 663) with no retry loop and no 502/504 branching — every non-200 status uniformly becomes `FeatureFlagError.apiError(...)`. The spec-compliant implementation (`isRetryableFlagsFetchError`, `fetchWithRetry`, exponential 300ms/600ms backoff) genuinely exists in `packages/core/src/posthog-core-stateless.ts:192-206,743` but zero references from `packages/browser` confirm it isn't used there. Upgraded from 🟡 Partial (prior audit) to ❌ Fail this run: there is no partial retry mechanism at all for this specific, spec-mandated behavior — the base request infrastructure (transport fallback, compression) working correctly doesn't offset the complete absence of the specifically-required retry policy.
- **Backwards compatibility:** Backward-compatible — additive retry wrapper.
- **Remediation:** Add a 1-retry, 300ms→600ms exponential-backoff wrapper around the flags-endpoint request for transient errors and 502/504.

### n25 — Local Feature Flag Evaluator (➖ N/A)
- **Justification:** Re-confirmed, including the new starts_with/ends_with requirement added since the last audit: exhaustive grep for `starts_with`, `ends_with`, `not_starts_with`, `not_ends_with`, `icontains`, cohort/rollout-hashing logic across `packages/browser/src`, `packages/browser-common/src`, `packages/core/src` — zero matches. The browser SDK is confirmed to be a pure "consume the server's evaluated response" client with no local rule-matching engine of any kind; the new string-operator requirement is N/A for the identical underlying reason as the pre-existing local-evaluator requirements (no local evaluator exists to add operators to).

### n26 — Persistent Storage (🟡 Partial)
- **Spec requires:** A defined fallback chain reaching memory as a true last resort; `null` treated as removal; durable storage of queued outgoing events.
- **SDK currently:** Re-confirmed unchanged: `_buildStorage()` (`posthog-persistence.ts:186-237`) still falls back `localPlusCookieStore` → terminal `cookieStore`, never automatically reaching `memoryStore` (only via explicit `persistence: 'memory'` config). `_setProp` (line ~878/879) still stores literal `null` rather than deleting the key; only `unregister()` deletes. The outgoing event queue (`request-queue.ts:12`, `retry-queue.ts:44`) remains a plain in-memory array with no durable backing beyond `sendBeacon`-on-unload. Additionally confirmed this run: storage-write-failure warnings only surface when `config.debug` is true (default `false`), so failures are silent by default — a gap beyond what the prior audit flagged.
- **Backwards compatibility:** Needs deprecation path — changing `null`-via-`register()` semantics or adding automatic memory fallback could change subtle existing behavior.
- **Remediation:** Unchanged, plus: consider surfacing storage-write-failure warnings regardless of `debug` mode.

### n27 — Remote Config (🟡 Partial)
- **Spec requires:** Single, deduplicated in-flight config load; a clean config cache that is cleared on `reset()`.
- **SDK currently:** Re-confirmed: `RemoteConfigLoader` (`remote-config.ts`, full 153-line file read) still has no `_isLoading`/in-flight-dedup guard — `load()` runs unconditionally on every call. `session-recording.ts:363` still constructs a second, separate `new RemoteConfigLoader(this._instance).load()` distinct from the canonical instance at `posthog-core.ts:1133`, confirmed via direct grep this run — this is a real, uncoordinated second loader that can race the primary one, though it's scoped to a staleness-refresh path rather than blind duplication. `reset()` still preserves `SESSION_RECORDING_REMOTE_CONFIG` across the persistence clear (`posthog-core.ts:3141-3182`) — re-assessed this run as a deliberate, documented design choice for replay continuity (not an oversight), so this sub-point is downweighted but still a real, contestable deviation from a strict reading of the spec.
- **Backwards compatibility:** Backward-compatible for the in-flight guard/loader-reuse fix (internal correctness only). Needs deprecation path if the reset()-preserves-replay-config behavior is ever changed, since it's intentional.
- **Remediation:** Unchanged: add an in-flight guard; have session-recording reuse the primary loader instance.

### n28 — Retry Queue (🟡 Partial)
- **Spec requires:** A bounded retry queue, 429 treated as retryable, `Retry-After` honored, 413-specific shrink-and-retry.
- **SDK currently:** Re-confirmed unchanged, all four gaps verbatim: `_enqueue()` (`retry-queue.ts:105-124`) still has no capacity cap. The retry-classification conditional at line 82 (`response.statusCode !== 200 && (response.statusCode < 400 || response.statusCode >= 500)`) still puts 429 in the dropped, non-retryable 4xx bucket. No `Retry-After` header parsing exists anywhere (the separate `rate-limiter.ts` mechanism reads a JSON body field with a hardcoded 60s cooldown, unrelated to HTTP headers). No 413-specific shrink-and-retry. Real exponential backoff with jitter (`pickNextRetryDelay`, lines 26-33: 3000ms base × 2^retries, capped 30min, ±50% jitter) remains correctly implemented.
- **Backwards compatibility:** Needs deprecation path — changing drop/retry timing for 429/queue-cap could affect existing integrations; should ship with a permissive default.
- **Remediation:** Unchanged.

### n29 — Session Manager (🟡 Partial)
- **Spec requires:** Session creation/reuse, idle-timeout rotation, max-length rotation, cross-tab consistency, explicit reset.
- **SDK currently:** New finding this run (previously bundled under Get Session ID only, now assessed as its own contract): `sessionid.ts`'s `checkAndGetSessionAndWindowId(readOnly=false, ...)` computes `sessionPastMaximumLength` unconditionally (not gated on `readOnly`), but `activityTimeout` (idle-rotation) is fully skipped when `readOnly=true` (`!noSessionId && !readOnly && this._sessionHasBeenIdleTooLong(...)`), and the idle timer is only re-armed on non-readOnly calls — though the constructor arms a background timer once unconditionally at init, so idle rotation can still eventually fire passively even under pure getter-polling. Core rotation logic (max-length, cross-tab, explicit `reset()`) is correctly implemented and verified. This is the same underlying mechanism flagged under Get Session ID (n9) but assessed here as an internal-behavior contract in its own right — downgraded from ✅ (prior audit) to 🟡 Partial since the idle-rotation gap is a genuine, code-verified deviation from full spec compliance, not merely a getter-level nuance.
- **Backwards compatibility:** Needs deprecation path — same reasoning as n9.
- **Remediation:** Same as n9: document semantics or add an activity-updating read path.

### n30 — Session Replay Ingestion Controls (🟡 Partial)
- **Spec requires:** Reading a linked feature flag for replay gating SHALL NOT send `$feature_flag_called` (since 2026-12-11; before that, a report was required); URL-trigger activation should release the "interaction hold" alongside event triggers.
- **SDK currently:** Re-confirmed both gaps unchanged: linked-flag resolution still uses a passive `onFeatureFlags(...)` subscription (`triggerMatching.ts:391-430`) over already-cached flag state, never calling `getFeatureFlag()`/`isFeatureEnabled()` (the only two call sites that emit `$feature_flag_called`, `posthog-featureflags.ts:949`) — so linked-flag evaluation for replay gating is still never reported as a flag call. Confirmed this run that "only event triggers release the interaction hold" is a **deliberate, explicitly-commented design decision** in `lazy-loaded-session-recorder.ts` ("URL and linked-flag activations never release — they fire without a human present"), not an oversight — still a literal spec deviation but with documented intent. New finding: no validation/clamping of `minimumDurationMilliseconds` (unlike `sampleRate`, which has `_validateSampleRate`).
- **Linked flag report reversed (2026-12-11, change `stop-internal-flag-called`):** reading the V1 linked flag or a V2 flag leg SHALL NOT send `$feature_flag_called` (`session-replay-ingestion-controls`, "Linked feature flag gating"; `session-replay-trigger-groups`, "Flag leg"). This reverses change `report-replay-linked-flag-as-called` (2026-12-01). At `90117b108` the browser sends the event through `_reportFlagCalled` (`packages/browser-common/src/replay/trigger-matching.ts:530`, `:572-588`), so it does not conform; `@posthog/browser` runs the same matcher. [PostHog/posthog-js](https://github.com/PostHog/posthog-js) branch `fix/stop-internal-flag-called` at `1bfe62400` removes the report ([PostHog/posthog-js#6172](https://github.com/PostHog/posthog-js/pull/6172)). Not compliant until it ships.
- **Backwards compatibility:** Backward-compatible — both fixes only add new cases, no removal of existing capability.
- **Remediation:** Unchanged, plus: validate/clamp `minimumDurationMilliseconds` with a warning on malformed input.

### n31 — Session Replay Privacy (✅ Contract correction)
- **Spec requires:** Config-driven masking, markup controls, client-over-remote precedence, and mandatory header/path/size cleaning before custom network masking. A custom `maskCapturedNetworkRequestFn` replaces default body-content scrubbing; without a callback, default scrubbing runs.
- **SDK evidence:** Re-verified directly at `6538babc` against the full new requirement, and the SDK satisfies every scenario it adds. `packages/browser/src/extensions/replay/external/config.ts:322-354` branches on whether a modern callback is supplied: with one, `enforcedCleaningFn` (mandatory header redaction, size limits, ingestion-path filtering) runs first and a nullish mandatory result returns `undefined` **before** the callback is reached, and `scrubPayloads` is never called — so default body-content heuristics run neither before nor after the callback, exactly as the requirement states. Without a callback, `(data) => scrubPayloads(enforcedCleaningFn(data))` applies default scrubbing after mandatory cleaning. The deprecated `maskNetworkRequestFn` is adapted into the modern hook only when no modern callback is supplied, with a warning when both are set and the modern one taking precedence (`config.ts:299-320`) — and, because the adapter installs a modern callback, it also bypasses default body scrubbing, which is the behavior the spec's "Deprecated URL-only masking also replaces default body scrubbing" scenario describes. The initial-entry rule is implemented precisely: `requiredInitialMetadata` is built from `cleanedRequest` **before** the callback runs (with an explicit comment that callbacks may mutate their argument), carries an empty `name`, only required timing fields, and no customer-controlled server timings, and is returned when the callback result is nullish (`config.ts:332-351`). The throwing-callback rule is handled per record one level up, in `packages/browser/src/extensions/replay/external/network-plugin.ts:969-992`: the `maskRequestFn` call is wrapped in `try`/`catch`, a throw drops that record, sets `parentRequestDropped` so its derived server timings are dropped too, logs once per observer, and `return`s to continue the loop — so unrelated records in the same batch and later batches keep flowing and the exception never escapes the recorder. `isInitialMaskFallback` is also treated as dropped for derived server timings (`network-plugin.ts:983-986`). This is intentional behavior introduced by [posthog-js #1085](https://github.com/PostHog/posthog-js/pull/1085), not a privacy-ordering gap. The original assessment of the other masking controls is carried forward from 2026-08-10 and was not re-inspected this run. DOM mask traversal remains outside this audit's scope in the separate `@posthog/rrweb-record` fork.
- **2026-11-24 (sdk-specs change `add-mobile-remote-masking`):** the new requirement "Browser masking
  precedence is unchanged" (`openspec/specs/session-replay-privacy/spec.md:641`) records the browser
  baseline: `client ?? server` per field, applied at recorder start, with no read of `masking.mobile`.
  It cites `origin/main` `f05a993f9`
  (`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:682-713`, tests
  `packages/browser/src/__tests__/extensions/replay/lazy-sessionrecording.test.ts:1030-1041` and `:6580`). The row stays ✅.
- **Backwards compatibility:** The earlier claim that unconditional pre-hook body scrubbing is additive/backward-compatible was incorrect. It can redact harmless JSON (`author` matches `auth`) before the callback can parse or sanitize it, breaking the deliberate override contract. See [the review of #5129](https://github.com/PostHog/posthog-js/pull/5129#discussion_r4119504513).
- **Remediation:** Finding withdrawn after correcting the spec. Preserve mandatory cleaning and custom ownership of body scrubbing; no SDK change is required for this ordering.

### n32 — Surveys (🟡 Partial)
- **Spec requires:** Opt-out should prevent survey fetch/display (not just the resulting event); `reset()` should clear all seen/in-progress/abandoned survey state; `survey abandoned` should carry the same `$set` marker as `sent`/`dismissed`.
- **SDK currently:** Re-confirmed all three gaps unchanged: `posthog-surveys.ts:125` still only checks `consent.isOptedOut()` inside the `cookieless_mode` branch — in standard mode, surveys are still fetched from `/api/surveys/` and rendered for opted-out users; only the resulting `capture()` is suppressed downstream. `reset()`'s storage sweep (`posthog-surveys.ts:91-110`) still only clears `SURVEY_SEEN_PREFIX`/`SURVEY_IN_PROGRESS_PREFIX`, never `SURVEY_ABANDONED_PREFIX` (`utils/survey-utils.ts:20`), even though `sendSurveyAbandonedEvent` writes a permanent dedupe flag under that prefix. `sendSurveyAbandonedEvent` (`surveys-extension-utils.tsx:533-535`) still has no `$set` marker, unlike `sendSurveyEvent`/`dismissedSurveyEvent` (lines 435-449, 494-500).
- **Survey eligibility reads (2026-12-11, change `stop-internal-flag-called`):** every eligibility read SHALL NOT send `$feature_flag_called`, whatever the key prefix (`surveys`, "Survey eligibility flag reads emit no usage event"). At `90117b108` only `survey-targeting-` keys are silent (`packages/browser-common/src/surveys-renderer.tsx:807-809`); other keys send the event. [PostHog/posthog-js](https://github.com/PostHog/posthog-js) branch `fix/stop-internal-flag-called` at `1bfe62400` makes every read silent ([PostHog/posthog-js#6172](https://github.com/PostHog/posthog-js/pull/6172)). Not re-scored here.
- **Backwards compatibility:** Needs deprecation path for the opt-out fetch/display gating fix (visible behavior change for opted-out users). Backward-compatible for the `reset()` sweep and `$set` marker fixes.
- **Remediation:** Unchanged.

### n33 — Logs (🟡 Partial)
- **Spec requires:** Correctly-ordered/monotonic timestamps, durable/persisted queue surviving reload where feasible, standard OTLP attribute encoding, gzip `Content-Encoding` signaling, retry policy including 408/`Retry-After` handling.
- **SDK currently:** New findings this run (downgraded from ✅ in prior audit, which did not inspect this deeply): (1) **Re-verified and sharpened this run against sdk-specs PR [#91](https://github.com/PostHog/sdk-specs/pull/91):** `timestampToUnixNano` is still a one-line `String(timestampMs) + '000000'` (`packages/core/src/logs/logs-utils.ts:51-53`), consumed for both `timeUnixNano` and `observedTimeUnixNano` (`:88,145-146`), with **no monotonic step of any kind** — grep for a previous-timestamp cursor across `packages/core/src/logs/` returns nothing. PR [#91](https://github.com/PostHog/sdk-specs/pull/91) replaced the old "SHOULD preserve strictly increasing timestamps (e.g. a monotonic +1ns bump)" with a concrete floor: each record at least **1 µs** after the previous one, `max(clockNanos, previous + 1_000)`, because PostHog stores log timestamps at microsecond precision and a smaller step is discarded on ingestion. It also now permits keeping a sub-millisecond clock rather than truncating. posthog-js does neither: two logs captured in the same millisecond still get byte-identical timestamps and lose their order on ingestion, and the SDK's own test locks the truncation in (`logs-utils.spec.ts:126,139` assert `/^\d+000000$/`). This matters more here than elsewhere because `logs` was realigned to posthog-js as the reference implementation (sdk-specs PRs [#56](https://github.com/PostHog/sdk-specs/pull/56)/[#58](https://github.com/PostHog/sdk-specs/pull/58)/[#61](https://github.com/PostHog/sdk-specs/pull/61)), so the reference is currently behind its own spec. (2) `posthog-logs.ts:72-73` is explicitly in-memory only ("do not survive a page reload"), and the queue is wiped on `reset()` (`posthog-logs.ts:181-187`, `this._queue = []`), contradicting a "queue preserved across reset" expectation. (3) Integer attributes emit as numeric `intValue` rather than stringified int64, and objects are `JSON.stringify`'d into `stringValue` rather than recursive `kvlistValue` (`logs-utils.ts:57-58,68-71`) — partial OTLP attribute-encoding deviation. (4) `os.name`/`os.version` resource attributes never emitted. (5) Compression is signaled only via a `?compression=` query param, never a `Content-Encoding: gzip` header. (6) HTTP 408 is misclassified as non-retriable/dropped; no `Retry-After` handling; retries indefinitely via re-arm rather than a bounded `maxRetries`-drop. Core pipeline (public API, gating order, severity mapping, envelope shape, transport, `beforeSend` — fully implemented on web contrary to the spec's "web MAY omit" allowance) is otherwise solid. Confirmed `posthog-conversations-types.ts` (a support-chat widget data model) is unrelated to logs/OTLP.
- **Backwards compatibility:** Backward-compatible for timestamp/attribute-encoding/compression-header/retry fixes (internal correctness). Needs deprecation path for making the queue durable-by-default or preserved-across-reset, since that changes observable behavior on reload/reset.
- **Remediation:** Implement the spec's exact formula in `timestampToUnixNano` — hold the previously emitted nanosecond value per logger and return `max(clockNanos, previous + 1_000)`, taking the finer clock where one is available (`performance.timeOrigin + performance.now()` in the browser) instead of truncating to milliseconds — and update `logs-utils.spec.ts:126,139` to assert the ≥1,000 ns step rather than `/^\d+000000$/`; consider preserving the queue across `reset()` (not necessarily across page reload); align attribute encoding with OTLP int64/kvlistValue conventions; set `Content-Encoding: gzip`; treat 408 as retryable and honor `Retry-After`.

### n34 — Traces (❌ Fail)
- **Spec requires:** A generic APM tracing capability — `startSpan`/`withSpan`, W3C traceparent interop, OTLP span data model, transport to `POST {host}/i/v1/traces`.
- **SDK currently:** Re-confirmed unchanged across the entire monorepo (not just browser): exhaustive grep for `startSpan`, `withSpan`, `traceparent`, `resourceSpans`, `/i/v1/traces`, `getActiveSpan` — zero hits anywhere, including `packages/browser`, `packages/core`, and `packages/ai`. `packages/ai/src/otel/` is confirmed categorically different: it filters/exports only AI-generation spans (name/attributes starting `gen_ai.`/`llm.`/`ai.`/`traceloop.`) from an externally-supplied OTel SDK to `/i/v0/ai/otel` (not `/i/v1/traces`), with an explicit doc comment that all other spans are silently dropped — no span creation API of its own. `captureTraceFeedback`/`captureTraceMetric` (`posthog-core.ts:4476-4500`) only attach feedback/metrics to an externally-generated `$ai_trace_id`, no span creation. The `posthog-conversations-types.ts`/`extensions/conversations/` surface (new since the prior audit) is confirmed this run to be an unrelated live-chat/support-widget data model (`Message`, TipTap rich text, `Ticket` types) with zero trace/span relevance.
- **Backwards compatibility:** Backward-compatible — wholly new, opt-in feature.
- **Remediation:** Unchanged: implement a generic tracing/span API and OTLP `/i/v1/traces` transport, using the `logs` pipeline as an architectural template.

### n35 — Exception Event Metadata (🟡 Partial)
- **Spec requires:** `both`. Every entry in a final SDK-generated event carries a `mechanism` with `exception_id`; nested entries carry `parent_id` and a canonical relationship `source` (`cause`, `context`, `unwrap`, `member`, `suppressed`, `inner`) and `mechanism.type: "chained"`; the outermost entry omits `source` and has `exception_id: 0`. Unknown optional fields are **omitted**, never `false`/`""`/`null`. Nested entries keep their own handled state and MUST NOT inherit the outermost one. `mechanism.type` on the outermost entry names the capture-boundary category, with `onuncaughtexception`, `onunhandledrejection`, `onconsole`, `logger`, and others listed as common values and `generic` reserved for "public or manual capture ... unless a more specific integration category is known". Event-level `$exception_source` names the concrete integration, and the spec fixes canonical first-party values for exactly this SDK's hooks: `browser.window_onerror`, `browser.unhandledrejection`, and `browser.console`. Cycles must be detected, at most 50 entries serialized, and at most 1,000 aggregate members inspected per event on one shared budget.
- **SDK currently:** First audit of this contract for posthog-js, and the producer envelope is **the most complete of any SDK in this matrix** — most of what the other audited SDKs are missing entirely is implemented here and regression-tested. `ErrorPropertiesBuilder.convertToExceptionList` (`packages/core/src/error-tracking/error-properties-builder.ts:118-157`) walks the tree depth-first, parent-before-child, assigning `exception_id` from the growing list length (so the outermost is `0`), and gives every nested entry `type: 'chained'`, its `parent_id`, and a canonical `source` — `'cause'` for `error.cause` and `'member'` for `AggregateError` members, both canonical values, with the outermost entry correctly carrying no `source` at all. Crucially, the nested branch emits **no `handled` field**, so a nested entry never inherits the outermost disposition — the exact violation found in posthog-python, posthog-node, posthog-ios, posthog-php, and posthog-dotnet. `synthetic` is per-entry from the coercer rather than a fixed literal, and the outermost `handled` is written only when the hint supplies a boolean or is absent (defaulting to `true`, which the spec endorses for manual capture). The caps are implemented to the letter: `MAX_EXCEPTIONS = 50`, `MAX_AGGREGATE_MEMBER_INSPECTIONS = 1000`, a `seen` set for cycle detection, and a bounded prototype walk for cross-realm `AggregateError` detection (`:20-22,170-186,194-245`). A dedicated spec file (`error-properties-builder.aggregate-errors.spec.ts`) asserts the `exception_id`/`parent_id`/`source` triples directly. **Two confirmed gaps, both on capture-boundary provenance rather than the envelope.** (1) **`$exception_source` is never set.** Grep for `exception_source` across all of `packages/` returns exactly one hit — a Playwright assertion that it is `undefined` (`packages/browser/playwright/mocked/error-tracking/capture-exception.spec.ts:152`) — so all three canonical browser values the spec names for this SDK are absent, and the absence is locked in by a test. (2) **The two global handlers do not declare their capture category.** `wrapOnError` and `wrapUnhandledRejection` pass `mechanism: { handled: false }` with no `type` (`packages/browser/src/entrypoints/exception-autocapture.ts:74,101`), and because `buildFromUnknown` only falls back to its `{ handled: true, type: 'generic' }` default when **no** mechanism is supplied, a supplied mechanism without a `type` lands on the `'generic'` fallback inside `convertToExceptionList` (`error-properties-builder.ts:125`). Uncaught errors and unhandled rejections are therefore categorized as `generic` — "public or manual capture" — instead of `onuncaughtexception`/`onunhandledrejection`, which the spec lists as the common categories and which the SDK's own test fixtures already expect (`error-properties-builder.aggregate-errors.spec.ts:214`). The console integration gets this right (`type: 'onconsole'`, `:142`), which shows the mechanism is threaded correctly and only the two handlers were missed. Minor, not scored: `$exception_level` is a fixed `'error'` boundary default (`error-properties-builder.ts:55`), which the spec permits, but the Sentry integration forwards `event.level` straight through (`packages/browser/src/extensions/sentry-integration.ts:119-124`) with no normalization of `warn`→`warning` or `critical`→`fatal`.
- **Backwards compatibility:** Backward-compatible for both. `$exception_source` is a new event property. Adding `type` to the two handlers' mechanism objects replaces a fallback value that carries no boundary information with the correct category, and nothing can be depending on `generic` being right for an uncaught error — error-tracking grouping keys on exception type and stack, not on the mechanism category.
- **Remediation:** Set `mechanism.type` to `'onuncaughtexception'` in `wrapOnError` and `'onunhandledrejection'` in `wrapUnhandledRejection` (`packages/browser/src/entrypoints/exception-autocapture.ts:74,101`), alongside the `handled: false` they already pass. Thread an `$exception_source` through `buildFromUnknown`'s hint and set `browser.window_onerror`, `browser.unhandledrejection`, and `browser.console` at those three boundaries, leaving it unset for generic manual `captureException` as the spec requires; update `capture-exception.spec.ts:152` accordingly. Optionally normalize the Sentry integration's forwarded level to the canonical vocabulary.

### n36 — Session Replay Debug Properties (🟡 Partial)
- **Spec requires:** `client`. Re-scored 2026-10-07 against sdk-specs `d078270`, after PR [#96](https://github.com/PostHog/sdk-specs/pull/96) (`c414d50`) rewrote this contract; the file-header baseline `75c8f5d` predates it. The keys now come in two tiers. A short list of *required keys* (on the browser: `$recording_status`, the three trigger-status keys, `$sdk_debug_replay_internal_buffer_length`, `$sdk_debug_recording_script_not_loaded`, `$sdk_debug_replay_rrweb_error`, and `$sdk_debug_replay_flushed_size`) SHALL go on every captured event except `$snapshot` and the minimal `$feature_flag_called` envelope (spec "Attach debug properties to every captured event except `$snapshot`", `spec.md:30-60`). The rest form an *optional bundle* that SHALL go only on eligible SDK events — names starting with `$`, excluding `$feature_flag_called`, `$snapshot`, and `$$heatmap` (`:131-133`, scenario `:164`) — and at most once per 30-second window per SDK instance (`:194-197`, scenario `:263`). On the browser, "posthog-js without the session-recording extension produces none" of these keys: the mobile `$recording_status: disabled` fallback is a deliberate mobile divergence (`:45-49`, `:857`, `:870-873`, scenario `:914` "No session-recording extension attaches nothing (browser)"). Finally, the SDK SHALL report `$recording_status: disabled` on events captured after an explicit `stopSessionRecording()` and SHALL NOT attach a stale `$sdk_debug_replay_flush_hold_reason` (`:924-927`, scenario `:944`).
- **SDK currently:** The tiering, gating, and throttle match the spec exactly. `REQUIRED_REPLAY_PROPERTIES` lists the eight browser required keys (`packages/browser/src/posthog-core.ts:191-200`). `isReplayDebugEvent` applies the `$`-prefix rule and excludes `$feature_flag_called`, `$$heatmap`, and `$snapshot` (`:201-204`). The merge copies a key only when the event is eligible and the window is open, or when the key is required (`:2189-2197`), and the 30 s window is armed after `before_send` accepts the event (`REPLAY_DEBUG_PROPERTIES_INTERVAL_MS = 30_000`, `:202`, `:1979-1982`). `$snapshot` returns before the debug block (`:2155-2166`), and the minimal `$feature_flag_called` envelope is rebuilt from an allowlist (`minimizeFlagCalledEventProperties`, `packages/core/src/featureFlagUtils.ts:264-277`, called at `posthog-core.ts:1930`), which drops every replay key. With no session-recording extension (not bundled, or cookieless mode, `:1197-1198`) the `if (this.sessionRecording)` guard at `:2189` attaches no replay key, which is what spec scenario `:914` requires. **One confirmed gap: after `stopSessionRecording()` on a loaded recorder, events keep the pre-stop status instead of `disabled`.** `stopSessionRecording()` is `set_config({ disable_session_recording: true })` (`:4382-4384`), which calls `sessionRecording.startIfEnabledOrStop()` (`:4271`). That sets `_recordingStatus = DISABLED` and stops the lazy recorder (`extensions/replay/session-recording.ts:166-168`, `:230-234`), but the recorder object stays attached, and the `status` getter prefers it over `_recordingStatus` (`:101-106`). The recorder's own `status` asks its strategy (`external/lazy-loaded-session-recorder.ts:2098-2114`), and both strategies hardcode `isRecordingEnabled: true` (`external/recording-strategies.ts:208`, `:391`), so `$recording_status` (`lazy-loaded-session-recorder.ts:2769`) still reads `active`, `sampled`, or `buffering`. A runtime check at `6538babc` confirmed it: in `lazy-sessionrecording.test.ts`'s own fixture, after remote config started the recorder, setting `disable_session_recording` and calling `startIfEnabledOrStop()` left `started: false` and `_recordingStatus: 'disabled'`, while `status` and `sdkDebugProperties.$recording_status` both stayed `'active'` (plain config) and `'buffering'` (with an event trigger). The hold-reason half of the stop requirement is met: `stop()` releases the hold (`lazy-loaded-session-recorder.ts:1573`). No posthog-js test asserts `$recording_status` after a stop.
- **2026-11-18 re-score against sdk-specs change `drop-replay-debug-keys-when-replay-off`:** the new requirement "Attach only the disabled shape while replay is intentionally off" (`openspec/specs/session-replay-debug-properties/spec.md:1236`) widens this gap. While replay is intentionally off (local config, explicit stop, opt-out, or a persisted remote config with `sessionRecording: false`), an event SHALL carry `$recording_status: disabled` and none of the removal set (`$sdk_debug_replay_*`, `$sdk_debug_rrweb_*`, `$sdk_debug_recording_script_not_loaded`, `$sdk_debug_session_start`), and the gate SHALL be evaluated per event. At posthog-js `origin/main` `16e3f63b9` three paths miss it. (1) The explicit stop above also keeps the recorder's own keys (`external/lazy-loaded-session-recorder.ts:2822-2836`), not just the wrong status (scenario "An explicit stop mid-session switches the next event to the off shape", `openspec/specs/session-replay-debug-properties/spec.md:1376`; scenario "A started browser recorder reports disabled after a stop", `:1036`). (2) A remote `sessionRecording: false` on a started recorder persists the config and discards the recording without a status change (`extensions/replay/session-recording.ts:335-339`), so later events keep the recorder's status and keys (scenario `openspec/specs/session-replay-debug-properties/spec.md:1385`). (3) With no recorder, `sdkDebugProperties` merges the session-persisted keys before `{ $recording_status }` (`session-recording.ts:489-497`, key list `:51-61`), so a reload in the same session after a remote-off, or with `disable_session_recording`, still attaches them (scenario `openspec/specs/session-replay-debug-properties/spec.md:1367`). Off at load otherwise conforms. Fix in progress: [PostHog/posthog-js#5797](https://github.com/PostHog/posthog-js/pull/5797) (open; closes this note when merged).
- **Backwards compatibility:** Backward-compatible. The fix changes `$recording_status` only on events captured after an explicit stop, where today's `active`/`buffering` value is wrong, since the recorder is not running.
- **Remediation:** Gate the debug map on replay state (the persisted remote `enabled` value AND the client flag AND not opted out; awaiting the first config is not off), never on `$recording_status`. While off, return only `{ $recording_status: 'disabled' }` and filter the session-persisted keys at attach time without deleting them. As part of that, make the post-stop status `disabled` while the lazy recorder is still attached. Either have `SessionRecording.status` return `_recordingStatus` when it is `DISABLED` (`extensions/replay/session-recording.ts:101-106`), or have `LazyLoadedSessionRecording.status` return `DISABLED` when the recorder is not started (`external/lazy-loaded-session-recorder.ts:2098-2114`). Add tests that stop recording, and that apply a remote `sessionRecording: false`, on a started recorder and assert a later event carries `$recording_status: 'disabled'` and none of the removal set, plus a reload after remote-off that attaches no persisted replay key. Do not add a `disabled` fallback to the `else` branch of `if (this.sessionRecording)` at `posthog-core.ts:2189`, because spec scenario `:914` requires the browser to attach no replay key when the extension is absent. Also stop claiming the 30 s window for an eligible event captured while replay is intentionally off: today the claim runs whenever the recording extension is installed (`origin/main` `04b89402b` `packages/browser/src/posthog-core.ts:2090-2093`), so the first eligible events after replay is turned back on can miss the bundle for up to 30 s.

### n37 — MCP Analytics (🟡 Partial)
- **Spec requires:** `server`, and the capability's applicability table names this SDK's add-on package by name: `posthog-js | @posthog/mcp`. Re-scored this run against `6968122`, after seven merged changes moved the contract since the last audit: client conversation ids read from a tool call's `_meta` ([#175](https://github.com/PostHog/sdk-specs/pull/175), [#176](https://github.com/PostHog/sdk-specs/pull/176)), the `$mcp_session_source` property ([#185](https://github.com/PostHog/sdk-specs/pull/185)), the `$mcp_error_status` derivation ([#212](https://github.com/PostHog/sdk-specs/pull/212)), the error classifier and `$mcp_error_expected` ([#184](https://github.com/PostHog/sdk-specs/pull/184)), the error message capture option ([#192](https://github.com/PostHog/sdk-specs/pull/192)), and the redaction reversal that drops the pattern-based personal-data pass over tool payloads ([#194](https://github.com/PostHog/sdk-specs/pull/194), reversing [#190](https://github.com/PostHog/sdk-specs/pull/190)).
- **SDK currently:** `packages/mcp` is now `@posthog/mcp` 1.2.2 (~8,400 lines across 35 extension modules) and remains the most complete implementation of this contract in any SDK. **The previous audit's headline gap is closed:** `$mcp_unknown_tool` is in the event vocabulary (`extensions/event-types.ts:23`, `extensions/constants.ts:37`) and is emitted instead of a `$mcp_tool_call` on both instrumentation paths — the high-level path decides on the registry lookup (`extensions/instrument-highlevel.ts:317`), the low-level path on its dispatcher lookup (`extensions/instrument-lowlevel.ts:150`), and both route through `publishUnknownToolEvent` (`extensions/instrumentation.ts:236-246,519-533`), so unknown names no longer inflate tool-call counts and error rates. `$mcp_error_status` is implemented, and implemented exactly as [#212](https://github.com/PostHog/sdk-specs/pull/212) specifies: `httpStatus` walks the `cause` chain inward, visits each error once, caps at 50 links, reads `status_code`, `statusCode`, `status` in that order on the error and then on its `response`, and accepts only an integer 100–599 (`extensions/exceptions.ts:62-100`). The redaction reversal needs no change: structured parameters and responses get only the credential passes (`sanitizeCapturedValue`), with PII redaction scoped to the agent-narrated intent (`extensions/sanitization.ts:25-56`), which is what [#194](https://github.com/PostHog/sdk-specs/pull/194) now describes. **Four gaps remain, three of them new contract surface this cycle:** (1) **No client conversation ids.** Rule 1 of "Session identity" — a conversation id in a `tools/call`'s `_meta`, which outranks the SDK's own handle — is unimplemented: grep across `packages/mcp/src` for `openai/session`, `vscode.conversationId`, and `codex-mcp-client` returns zero hits, and `resolveToolConversation` reads only the injected `conversation_id` argument (`extensions/conversation-id.ts:92-116`, `extensions/instrumentation.ts:186`). ChatGPT, Codex and VS Code therefore fall through to the handle or the transport, and a handle-free client is still asked for a handle. (2) **No `$mcp_session_source`.** The property is absent from the property vocabulary (`extensions/constants.ts:44-84`), so the fragmentation signal the spec's `SHOULD` exists for is unavailable. (3) **No error classifier and no `$mcp_error_expected`.** `MCPAnalyticsOptions` (`packages/mcp/src/types.ts:96-258`, read in full) has no classifier callback, and neither property name appears in the package, so every failure is unclassified and expected failures (rate limits, not-found) count as server errors. (4) **No error message capture option.** `$mcp_error_message` is always the thrown message or `isError` text (`extensions/constants.ts:51`); there is no option that replaces it and the `$exception` value with `Tool <name> returned an error`, so a host that turns payload capture off still ships failure text. Carried from the previous audit and still open: no `$mcp_input_required` (grep: zero hits), a `SHOULD` of "Optional events".
- **Backwards compatibility:** Backward-compatible, all four. Client conversation ids and `$mcp_session_source` only change which existing `$session_id` a call derives and add a property; the spec itself notes reading a client id "adds nothing the client sees". The classifier and the error message option are new off-by-default/opt-in options, and `$mcp_error_expected` is only set when a classifier or manual caller supplies it. `$mcp_input_required` is a new event name.
- **Remediation:** Add the three-row client table from "Session identity" (`openai/session`, `sessionId`, `vscode.conversationId`, each read only under its row's `User-Agent`/client-name recognition rule, checked in table order), derive `$session_id` from `<key> + ":" + <value>` with the existing FNV-1a helper in `extensions/ids.ts`, suppress `$mcp_conversation_id` on those calls, and make ChatGPT handle-free in the listing. Set `$mcp_session_source` wherever the session is resolved (`extensions/session.ts`). Add an `errorClassifier` option called exactly once per failed call that ends in a thrown error or an `isError` result — never for a cancelled task or an `input_required` sequence — and set `$mcp_error_expected` from its verdict, taking the same flag on the manual API. Add the error message capture option gating `$mcp_error_message` and the `$exception` value. Then add `$mcp_input_required`.

### n38 — Session Replay Trigger Groups (✅ Pass)

New row, new capability ([#241](https://github.com/PostHog/sdk-specs/pull/241), with
[#258](https://github.com/PostHog/sdk-specs/pull/258) on boolean flag matching). It is the first
scoring of this contract on any SDK, and posthog-js passes. That is a weaker signal than it sounds:
the spec names posthog-js as its reference shape throughout (`Reference shape: posthog-js
origin/main 480395c443 packages/browser-common/src/types/remote-config.ts:19-50`), so this row
records that the implementation the spec was written from still matches it at a later commit —
`50475c91`, with the config type now at `remote-config.ts:77-84`. What a fresh read confirms:

- **Version selection** — `const isV2 = config?.version === 2 && config?.triggerGroups && config.triggerGroups.length > 0` picks the V2 strategy (`packages/browser/src/extensions/replay/external/lazy-loaded-session-recorder.ts:1252`), and `V2TriggerGroupStrategy` ignores the V1 gating fields: `onRemoteConfig` reads only `triggerGroups`, then passes the config to `URLTriggerMatching` for the blocklist alone (`packages/browser-common/src/replay/recording-strategies.ts:375-390`).
- **Union across groups** — `triggerGroupsMatchSessionRecordingStatus` evaluates every group, records when **any** activated group is sampled in, buffers while any group is pending, and is otherwise disabled (`packages/browser-common/src/replay/trigger-matching.ts:830-895`). The order of the checks matches the spec's: `rrwebError`, then flags received, then enablement, then the **global** URL blocklist, then the per-group union.
- **Per-group sampling** — decided once per session and group from `sampleOnProperty(sessionId + groupId, sampleRate)`, the deterministic hash the requirement names, re-decided on a new session or a changed rate and otherwise read from the stored decision (`recording-strategies.ts:528-590`).
- **Effective minimum duration** — `getMinimumDuration` takes the lowest `minDurationMs` among **activated** groups only, ignoring pending ones (`recording-strategies.ts:409-427`), and it is read on each status call rather than cached, which is the "re-check the minimum on every flush" requirement.
- **Group-level property filters gate the event and URL legs only** — `_checkGroupLevelProperties` runs inside the URL-trigger and event-trigger activation paths and nowhere else, so it cannot gate the flag leg or a group with no conditions (`recording-strategies.ts:446-455`).
- **Stop group evaluation after the first flush** — implemented as the spec's `MAY`: `_hasCompletedInitialFlush` removes the event-trigger capture hook on the next event after the initial buffer flush (`recording-strategies.ts:471-478`).
- **`$snapshot` is not a trigger** — posthog-js is **exempt** by the requirement's own text: it applies to mobile and hybrid SDKs, and the spec records posthog-js's name-only matching as a benign divergence because the PostHog UI cannot select `$snapshot` as a trigger event.
- **Debug properties** — `$sdk_debug_replay_remote_trigger_matching_config` is registered as `v2_trigger_groups` with a group count on remote config (`recording-strategies.ts:384-388`).

**Scope of this ✅.** Verified against the version-selection, union, sampling, minimum-duration,
group-filter, blocklist, first-flush and debug-property requirements by reading the V2 strategy and
its matcher end to end. The leg-level requirements — event, URL, flag, remembered screen, property
filter semantics, regex engine — were read for shape rather than case by case against the spec's
1,688 lines. **This is the row other client SDKs will be measured against**, so a future run that
finds a mobile divergence should re-read the browser side before assuming the mobile SDK is wrong.

### Rows re-checked against this cycle's delta (2026-12-07)

**Session Replay Privacy (✅ retained).** The capability took +389 lines this cycle, all of it
mobile: [#247](https://github.com/PostHog/sdk-specs/pull/247) added five requirements about project
settings forcing text and image masking, scoped to `masking.mobile`. The sixth,
**"Browser masking precedence is unchanged"**, exists to record the baseline those diverge from:
browser replay merges client `session_recording` masking options with the project's remote
`masking` object per field as `client ?? server`, applies the result when the recorder starts,
defaults `maskAllInputs` to `true`, and **MUST NOT read `masking.mobile`**. The requirement cites
posthog-js as its reference and states it "changes no browser behavior". The row holds, and
[n31]'s 2026-09-28 contract correction stands.

**Surveys (🟡 retained — three new requirements met, three old gaps unchanged).** All three of
this cycle's additions are implemented: the **local surveys switch defaults to enabled**
(`disable_surveys: false` in the browser defaults, `packages/browser/src/posthog-core.ts:364`);
**survey targeting flag reads emit no usage event** — the eligibility read passes
`send_event: !flagKey.startsWith(SURVEY_TARGETING_FLAG_PREFIX)` with the prefix kept in sync with
the main repo's constant (`packages/browser-common/src/surveys-renderer.tsx:139,807`); and
**survey appearance `fontFamily`** is applied through `getFontFamily`, with `'inherit'` handled as
its own case and a default stack otherwise
(`packages/browser-common/src/surveys/surveys-extension-utils.tsx:40-47,106`) —
[#136](https://github.com/PostHog/sdk-specs/pull/136) was written from this implementation. The row
stays 🟡 on [n32]'s three gaps, each re-confirmed on fresh evidence at `50475c91`: the opt-out
check is still only inside the `cookielessMode` branch (`packages/browser-common/src/surveys.ts:223`),
`reset()`'s storage sweep still clears only `SURVEY_SEEN_PREFIX` and `SURVEY_IN_PROGRESS_PREFIX`
and never `SURVEY_ABANDONED_PREFIX` (`:194`), and the abandoned event still carries no `$set` marker.

**MCP Analytics (🟡 retained — three of four gaps closed).** `@posthog/mcp` moved 1.2.2 → 1.13.0
and is further ahead of every other SDK's MCP package than it was. Closed since the last audit:
**client conversation ids** — `extensions/client-conversation.ts` carries the per-client table with
`vscode.conversationId`, `com.anthropic/session` and `gen_ai.conversation.id` among its keys, which
is [#261](https://github.com/PostHog/sdk-specs/pull/261)'s six-row table; **`$mcp_session_source`**
— in the property vocabulary (`extensions/constants.ts:82`) with a typed
`MCPAnalyticsSessionSource` union of `host | conversation | transport | client_metadata | generated`
(`types.ts:420`); and the **error message capture option** — `captureErrorMessages`, which when
`false` replaces the message and the `$exception` value with `<subject> returned an error`
(`types.ts:329-333`, `extensions/posthog-events.ts:80`). `$mcp_input_required`, carried as an open
`SHOULD`, is also now implemented (`extensions/constants.ts:32`), and this cycle's **host
properties** requirement ([#268](https://github.com/PostHog/sdk-specs/pull/268)) is met by name:
`eventProperties` and `resultProperties` are both on the options type (`types.ts:278-300`), which
is the shape the spec records for `@posthog/mcp`. **The one gap left is [n37]'s (3): no error
classifier and no `$mcp_error_expected`** — grep across `packages/mcp/src` for
`mcp_error_expected` returns nothing, so an expected failure such as a rate limit or a not-found
still counts as a server error.

**Event Batcher (❌ retained, and the gap widened).** [#271](https://github.com/PostHog/sdk-specs/pull/271)
added a **client-only** requirement this cycle: a capture v1 client lane flushes once its queued
bytes reach the byte target, without waiting for `flushAt` or `flushInterval`. posthog-js has
neither trigger. `RequestQueue.enqueue` still only starts the flush timer
(`packages/browser/src/request-queue.ts:34-39`), the interval is still the only trigger and is
still clamped to 250–5000 ms, and there is no count threshold, no `maxBatchSize` cap and no
byte-aware boundary — so the new requirement lands on a row that already fails for the reasons
[n22] records. The spec-compliant batching engine in `packages/core` is still not imported by
`packages/browser`. One fix in `RequestQueue` would close [n22] and the new trigger together.
