# posthog-node — SDK Compliance

**Repo:** [PostHog/posthog-js](https://github.com/PostHog/posthog-js) (`packages/node` + `packages/core` — the standalone `posthog-node` repo is archived and its code now lives in this monorepo)
**Audited commit:** `8d484afb` ([commit](https://github.com/PostHog/posthog-js/commit/8d484afb5778a626399c04fe80a8938bdff5b799)) — **re-audited on 2026-12-21**, targeted scope, see [2026-12-21 re-audit](#2026-12-21-re-audit). Earlier pointers: `ffdb355c` (2026-11-23), `8c832754` (2026-11-02).
**Audited against sdk-specs commit:** `ff1106f` (the rows the 2026-12-21 scope names); `54f4457` for the rows the 2026-11-23 scope names; `be25182` for the rest
**Summary:** 14 ✅ · 22 🟡 · 4 ❌ · 35 ➖ · 0 ❓ (75 rows; 2026-11-23 at `ffdb355c` scored 11/23/4/32/0 on 70 rows)

**2026-12-01 spec change, not re-audited:** `capture` now has **Events omit the properties PostHog does not store** (change `stop-sending-dropped-event-properties`), whose note says when SDK releases ship. This SDK must stop adding `$active_feature_flags` (`packages/node/src/client.ts:417` and `packages/node/src/feature-flag-evaluations.ts:299` at posthog-js `4d7ccd3be`). `$feature/<key>` stays.

**Previous audit:** 2026-10-12 at `4f590b36` (64 rows, 9 ✅ · 21 🟡 · 4 ❌ · 29 ➖ · 1 ❓), with a
2026-10-19 correction that moved Traces ❌→❓.

**Scope of this run — targeted re-audit.** Two things drove it: the spec surface gained **four new
server-scope contracts** (Emails, AI Datasets, AI Scorers, Offline Evaluations), and the matrix's
**only ❓ cell** — Traces — was explicitly queued to be scored here. This run re-derived the four new
rows, scored Traces in full against `openspec/specs/traces/spec.md`, and re-checked the rows the
sdk-specs delta (`513d94c` → `be25182`) lands on: HTTP Client (#81 compression), Retry Queue (#132
jitter), Shutdown (#135 timeout-bounded drain), Evaluate Flags (#111 snapshot event control) and the
flag-getter option naming (#109). Rows outside those sets carry forward from 2026-10-12.

**Headline: the matrix has no Unknown cells for the first time.** Traces resolves to ✅ — see [n2],
which replaces the Unknown note with the evaluation it was waiting for.

**A note on repo layout:** The `PostHog/posthog-node` repository itself has been archived/redirected — its code was moved into the `posthog-js` monorepo and now lives at `packages/node` (Node-specific integration: the `PostHog` client class, Express/NestJS middleware, error-tracking stack-trace enrichment, feature-flag polling, the `captureAi`/`ai-capture` route, and the new `emails/` surface) and `packages/core` (the shared `@posthog/core` library also used by `packages/browser` and `packages/react-native`: the capture/batch/flush/retry engine in `posthog-core-stateless.ts`, the richer ambient-identity `posthog-core.ts` base class used only by client SDKs, and the `logs/`, `traces/` and `metrics/` OTLP pipelines). This audit inspects `packages/node/src` + `packages/core/src` only. `packages/node`'s `PostHogBackendClient` still extends the stateless `PostHogCoreStateless`, **not** the richer client-only `PostHogCore`, so most client-only ambient-identity/session/replay primitives simply don't exist on the Node class at all, making most N/A calls unusually clean-cut.

## 2026-12-21 re-audit

**Why this run:** rotation priority 1 — posthog-node was the oldest file in the matrix at four
rotation weeks, and six of this cycle's spec commits land on contracts it owns. The monorepo moved
from `ffdb355c` to `8d484afb`.

**Scope.** The five rows new to the file (App Actions, Identity Resolution, Session Replay Trigger
Groups, Flag Rules V2 Local Evaluation, Workload Identity — the first four of which are the
71→75 contract growth, all scored from scratch) plus the rows the `54f4457` → `ff1106f` spec delta
touches: Setup ([#245](https://github.com/PostHog/sdk-specs/pull/245)), Register/Unregister
(#245), Flag Definition Loader ([#323](https://github.com/PostHog/sdk-specs/pull/323),
[#305](https://github.com/PostHog/sdk-specs/pull/305)), Local Feature Flag Evaluator (#305,
[#234](https://github.com/PostHog/sdk-specs/pull/234),
[#285](https://github.com/PostHog/sdk-specs/pull/285)), Flush
([#309](https://github.com/PostHog/sdk-specs/pull/309)) and Capture AI
([#324](https://github.com/PostHog/sdk-specs/pull/324),
[#276](https://github.com/PostHog/sdk-specs/pull/276)). Every other row carries forward from
2026-11-23 at `ffdb355c`.

**Headline: capture v1 is now the only capture path.** `warnIfCaptureModeSet()`
(`packages/node/src/client.ts:1180-1186`) logs that `POSTHOG_CAPTURE_MODE` "is no longer read.
Capture always uses capture v1." The v1 lane that [n9](#n9) described as opt-in-only is therefore
the default, which changes that note from latent to live — see the rewritten [n9](#n9).

**Three rows moved up on code, and one new row lands ✅**

- **Capture AI 🟡 → ✅.** The only gap was a client-level `privacyMode` that was declared but never
  read. It is now a real property: `public readonly privacyMode: boolean` (`client.ts:557`) assigned
  from the normalized options (`:682`), so `new PostHog(key, { privacyMode: true })` reaches the
  `packages/ai` wrappers the way the type always claimed. Separately the row's oversize behavior was
  re-checked against the two capture-ai changes of this cycle and both are implemented: the cap is
  learned from capture (`AiEventCap`, constructed at `client.ts:675` and fed by the sender's
  `onMaxEventBytes` hook, `packages/core/src/capture-v1/sender.ts:124-129`), and an oversized event
  is sent without its AI content rather than dropped, with
  `$ai_content_removal_reason: 'event_too_large'` and `$ai_event_bytes_before_removal`
  (`packages/node/src/types.ts:425-435`, `stripAiContent` at `sender.ts:253-260`).
- **Local Feature Flag Evaluator 🟡 → ✅.** All three gaps [n24](#n24) carried are closed.
  (1) Non-scalar group keys: `isUsableGroupKey` now accepts only a non-empty string or a finite
  number and `usableGroupKey` returns `undefined` for anything else
  (`packages/node/src/extensions/feature-flags/feature-flags.ts:1656-1666`), so a boolean or object
  key no longer buckets on `"true"` or `"[object Object]"`. (2) The quantified-group regex class is
  now deferred (`packages/core/src/featureFlagLocalEvaluation.ts:431-435`, which names `(a+)+` in
  its own comment). (3) The acceptance-asset gap is moot. Newly checked this run and also met:
  the condition loop `continue`s past a filter it cannot check and lets a later definitive
  no-match win (#234, `feature-flags.ts:1030-1052`); `PROPERTY_FILTER_TYPES` closes the set of
  filter types the evaluator will read (#285, `:1892`); and config version 1 dates are read in the
  project's timezone (#305, `readDatesInTimeZone` at `:1933-1950`, fed by
  `this.timeZone = knownTimeZone(flagData.timezone)` at `:1156`).
- **Setup ➖ → 🟡.** Not a regression: [#245](https://github.com/PostHog/sdk-specs/pull/245) changed
  the spec's applicability from `client` to `both`, so the row now bites on a server SDK. See
  [n30](#n30).
- **Flag Rules V2 Local Evaluation — new row, ✅, and the first full implementation in the matrix.**
  See the evidence below.

**Flag Rules V2 Local Evaluation, scored from scratch.** posthog-node meets every requirement of
`openspec/specs/flag-rules-v2-local-evaluation/spec.md`:

- **The feed.** `/flags/definitions?token=…&send_cohorts&v=2` on every load, poll and reload
  (`feature-flags.ts:1577-1579`), exactly one `v`, always `2`, with no option to send another value.
- **The cache field.** Config version 2 entries are kept separately under `flags_v2`
  (`CONFIG_V2_FLAGS_CACHE_FIELD`, `:46`, written at `:1503-1507`), and left out entirely for a
  project without such flags, so the data stays as before for a reader that cannot read them.
- **The parser and evaluator.** `feature-flags-v2.ts` (2,176 lines) parses each document once
  through a closed parser (`parseConfigV2`, `:313`) and returns a closed outcome union —
  `ConfigV2Evaluated | ConfigV2Inconclusive | ConfigV2Unsupported | ConfigV2EvaluationError`
  (`:174`) — which is the shape the fallback requirement needs.
- **Events.** The config version 2 attribution is assembled from the record and set on
  `$feature_flag_called` — `$feature_flag_config_version`, `$feature_flag_reason_code`,
  `$feature_flag_rule_id`, `$feature_flag_rule_type`, `$feature_flag_variant_key`
  (`packages/node/src/flag-events.ts:216-236`) — and survives event minimization (`:35-56`).
- **Dates.** Read in the project's timezone, with `Intl`-unresolvable names treated as unknown
  (`knownTimeZone`, `:1887`; `dateInTimeZone`, `:1942`) — which is what
  [#305](https://github.com/PostHog/sdk-specs/pull/305) now requires, and the reason this row is ✅
  here while posthog-python's equivalent was scored 🟡 one week earlier against the pre-#305 text.
- **Harness evidence.** The contract 13.1.0 corpus is vendored unchanged
  (`packages/node/src/__tests__/fixtures/feature_flag_rules_v2/SOURCE.json`, `contract_version`
  `13.1.0`) and replayed in process, and the adapter declares
  `feature_flags_local_evaluation_v2` only when the installed client actually asks for `v=2`
  (`compliance/node/v2/server.mjs:195`).

**Confirmed met on new spec text, no row moved**

- **Definition polling bounds ([#323](https://github.com/PostHog/sdk-specs/pull/323)).**
  `featureFlagsPollingInterval` documents and implements exactly the required shape: 30 seconds by
  default, a minimum of 5000 ms with a lower or negative value raised to it with a warning, and `0`
  or `null` to disable automatic polling with a startup warning (`packages/node/src/types.ts`,
  `featureFlagsPollingInterval`).
- **Definition snapshots retain the project's timezone ([#305](https://github.com/PostHog/sdk-specs/pull/305)).**
  The loader deserializes the feed's top-level `timezone` only when it is a string
  (`feature-flags.ts:1500-1502`), carries it on the snapshot (`:69`, `:1156`), writes it through to
  an external cache provider in a top-level `timezone` field (`cache.ts:32-36`), and clears it when
  a snapshot without one replaces it (`:1455`).
- **The natural-exit flush ([#309](https://github.com/PostHog/sdk-specs/pull/309)).**
  `packages/node/src/flush-on-exit.node.ts` installs one shared `beforeExit` listener through a
  `globalThis` symbol, with one `EXIT_FLUSH_TIMEOUT_MS = 5000` deadline computed once for every
  live client so many clients cannot each add the full timeout, weak references so a per-request
  client stays collectable, and the listener removed once no client is registered. Because
  `beforeExit` is not final, the client is not torn down — which is the branch the requirement
  specifically calls out for Node. This is the half of [n9](#n9) that is met.

**Not implemented, and conforming by abstaining**

- **Workload Identity** ([#314](https://github.com/PostHog/sdk-specs/pull/314)) — no
  `workloadIdentity` surface anywhere in `packages/node/src` or `packages/core/src`. The capability
  is a `MAY` for server SDKs, so this scores ➖ under the same conditional-applicability rule this
  file already applies to AI Datasets, AI Scorers and Offline Evaluations. Re-scope if the spec is
  ever widened to require it.

## 2026-11-23 re-audit

**Why this run:** rotation priority 2 — posthog-node was queued as the second slot, it is the one SDK
in the matrix that implements **Experiment Exposure**, and six of this cycle's spec commits land on
flag reads it owns. The monorepo moved from `8c832754` to `ffdb355c`.

**Scope.** The two rows new to the file (`Experiment Exposure`, `Get Remote Config Payload`, both
scored from scratch) plus the rows the `6968122` → `54f4457` spec delta touches: Feature Flag Called
Tracker ([#202](https://github.com/PostHog/sdk-specs/pull/202),
[#168](https://github.com/PostHog/sdk-specs/pull/168)), Local Feature Flag Evaluator
([#144](https://github.com/PostHog/sdk-specs/pull/144),
[#230](https://github.com/PostHog/sdk-specs/pull/230)), Flag Definition Loader
([#229](https://github.com/PostHog/sdk-specs/pull/229)), Evaluate Flags
([#231](https://github.com/PostHog/sdk-specs/pull/231)), Emails
([#228](https://github.com/PostHog/sdk-specs/pull/228)) and Capture Exception
([#224](https://github.com/PostHog/sdk-specs/pull/224)). Every other row carries forward from
2026-11-02 at `8c832754`. **No row moved on code** — the two status changes are both new rows.

**Confirmed met**

- **Key-scoped messaging paths ([#228](https://github.com/PostHog/sdk-specs/pull/228)).** The spec
  dropped `/api/projects/@current/` from the send and status routes on 2026-11-18, and posthog-node
  already sends the new ones: `SEND_PATH = '/api/messaging/send/email/'` and
  `STATUS_PATH = '/api/messaging/emails/{messageId}/'` (`packages/node/src/emails/emails.ts:37-39`).
  Emails stays ✅ ([n27](#n27)).
- **`early_exit` after an inconclusive group ([#230](https://github.com/PostHog/sdk-specs/pull/230)).**
  `_computeFlagLocally`'s condition loop (`packages/node/src/extensions/feature-flags/feature-flags.ts:683-689`)
  triggers `early_exit` only on `'out_of_rollout_bound'` — every filter matched and only the rollout
  excluded the identifier — and when an earlier group was inconclusive it `break`s and stays inconclusive
  instead of returning `false`, which is exactly the rule the change added.
- **A missing flag reports no value ([#202](https://github.com/PostHog/sdk-specs/pull/202)).** A read of an
  unknown key leaves `$feature_flag_response` `undefined` (`client.ts:2363-2365`), which the serializer
  drops; the empty string is never sent for a missing flag.

**New gaps on new spec text, recorded on rows that were already 🟡**

- **Locally evaluated reads omit `$feature_flag_version`** ([#168](https://github.com/PostHog/sdk-specs/pull/168)) —
  [n21](#n21).
- **A manual definition refresh resolves on failure** ([#229](https://github.com/PostHog/sdk-specs/pull/229)) —
  [n22](#n22).
- **Nested group quantification is not deferred** ([#144](https://github.com/PostHog/sdk-specs/pull/144)) —
  [n24](#n24).
- **A synthesized stack keeps the SDK's capture frame** ([#224](https://github.com/PostHog/sdk-specs/pull/224)) —
  [n7](#n7).
- **Probe coordination** ([#231](https://github.com/PostHog/sdk-specs/pull/231)) refines a requirement
  posthog-node does not implement at all; [n10](#n10) already carries it and is re-confirmed at
  `ffdb355c` — no negative-knowledge store, no definitions-generation counter and no in-flight probe map
  anywhere in `packages/node/src`.

| # | Contract | Status | Note |
|---|----------|--------|------|
| 1 | Logs | 🟡 | [n1] |
| 2 | Traces | ✅ | |
| 3 | Tracing Headers | 🟡 | [n3] |
| 4 | Alias | 🟡 | [n4] |
| 5 | Capture | 🟡 | [n5] |
| 6 | Capture AI | ✅ | |
| 7 | Capture Exception | 🟡 | [n7] |
| 8 | Create Person Profile | ➖ | client-side identity/profile-control API (`Applicability: client`); `createPersonProfile()` exists only on the client-only `PostHogCore` base class (`packages/core/src/posthog-core.ts:1508`), never on `PostHogCoreStateless`/`packages/node`; acceptance file is `@client`-only |
| 9 | Debug | ✅ | [n8] |
| 10 | Exception Steps | ➖ | spec applicability explicitly scopes the single-user buffer to client SDKs, with the most explicit server-exclusion language of any spec ("server/multi-tenant explicitly out of scope pending a follow-up spec"); acceptance is `@client` on every scenario; `ExceptionStepsBuffer` is consumed only by `packages/browser`/`packages/react-native`, zero references in `packages/node/src` |
| 11 | Flush | 🟡 | [n9] |
| 12 | Get Anonymous ID | ➖ | client-side ambient-identity getter (`Applicability: client`); `getAnonymousId()` exists only on `PostHogCore` (`posthog-core.ts:307`), unreachable from node; acceptance is `@client`-only |
| 13 | Get Distinct ID | ➖ | client-side ambient-identity getter (`Applicability: client`); no `getDistinctId()` on the Node client — every call takes an explicit `distinctId` argument. Note: acceptance file is now `@both` at the feature level with an explicit `@server` scenario ("Server SDKs do not expose ambient distinct id state") requiring server SDKs to positively assert the absence of this getter — Node satisfies this by omission, so the N/A verdict still holds, but the justification basis shifted from "no server scenario exists" to "a server scenario exists and is satisfied by not implementing the method" |
| 14 | Get Feature Flag | ✅ | |
| 15 | Get Feature Flag Payload | ✅ | |
| 16 | Get Feature Flag Result | ✅ | |
| 17 | Get Feature Flags | ✅ | |
| 18 | Get Feature Flags And Payloads | ✅ | |
| 19 | Evaluate Flags | 🟡 | [n10] |
| 20 | Get Session ID | ➖ | client-side ambient session-manager read (`Applicability: client`); node's only "session id" concept is a caller-supplied `AsyncLocalStorage` correlation value for stamping outgoing events/headers, not an ambient create/rotate/persist manager; acceptance is `@client`-only |
| 21 | Group | ➖ | client-side ambient-context setter (`Applicability: client`); no method named `group()` exists anywhere in `packages/node/src` — node exposes `groupIdentify()`/`groupIdentifyImmediate()` instead, matching the spec's own stated server-SDK alternative; acceptance is `@client`-only |
| 22 | Group Identify | 🟡 | [n11] |
| 23 | Identify | 🟡 | [n12] |
| 24 | Is Feature Enabled | 🟡 | [n13] |
| 25 | Is Opt Out | ➖ | client-side persisted consent-state getter (`Applicability: client`); acceptance is `@client`-only; node has an internal `optedOut` getter (`packages/core/src/posthog-core-stateless.ts:402`) but never exposes an `isOptedOut()`/`isOptOut()`-named public method |
| 26 | Is Session Replay Active | ➖ | client-side session-replay status getter (`Applicability: client`); zero matches for `isSessionReplayActive` anywhere in `packages/node`/`packages/core`; acceptance is `@client`-only |
| 27 | On Feature Flags | ➖ | client-side callback/event surface tied to ambient flag state (`Applicability: client`); `onFeatureFlags()` exists only on `PostHogCore`, unreachable from node; acceptance is `@client`-only |
| 28 | Opt In | ➖ | client-side persistent per-user consent toggle (`Applicability: client`); acceptance is `@client`-only; node has an internal `optIn()`/`optOut()` pair on `PostHogCoreStateless` but the Node client publicly renames these `enable()`/`disable()` (`client.ts:664,682`), not the canonical `optIn`/`optOut` contract |
| 29 | Register | 🟡 | [n14] |
| 30 | Reload Feature Flags | ➖ | client-side ambient per-identity flag-cache refresh primitive (`Applicability: client`); acceptance is `@client`-only; node's same-named `reloadFeatureFlags()` (`client.ts:2363`) is a structurally different primitive — refreshes the global local-evaluation rule-definitions cache, not an ambient per-identity flag-value cache |
| 31 | Reset | ➖ | client-side ambient-identity/session/super-properties clear, including the spec's new bootstrap-options reset extension (`Applicability: client`); zero `bootstrap` references anywhere in `packages/node/src`; the only `reset(` symbol in node is an unrelated internal AI-metrics counter reset (`client.ts:2589`, `this._metrics.reset()`); acceptance is `@client`-only |
| 32 | Reset Group Properties For Flags | ❌ | [n15] |
| 33 | Reset Person Properties For Flags | ❌ | [n15] |
| 34 | Screen | ➖ | client-side screen-view capture primitive (`Applicability: client`); `screen(` exists only in `packages/react-native`, zero hits in `packages/node`/`packages/core`; acceptance is `@client`-only |
| 35 | Set Group Properties For Flags | ❌ | [n15] |
| 36 | Set Person Properties | ✅ | [n16] |
| 37 | Set Person Properties For Flags | ❌ | [n15] |
| 38 | Setup | 🟡 | [n30] |
| 39 | Shutdown | 🟡 | [n17] |
| 40 | Start Session Recording | ➖ | client-side session-replay control (`Applicability: client`); acceptance is `@client`-only |
| 41 | Stop Session Recording | ➖ | client-side session-replay control (`Applicability: client`); acceptance is `@client`-only |
| 42 | Unregister | 🟡 | [n14] |
| 43 | Application Lifecycle | ➖ | mobile/native app install/foreground/background lifecycle; spec explicitly excludes server SDKs; acceptance is `@client`-only |
| 44 | Autocapture | ➖ | browser/mobile UI-event auto-capture; spec explicitly excludes server SDKs ("do not own a UI event stream"); node's own `extensions/error-tracking/autocapture.ts` is a same-named but unrelated concept (`uncaughtException`/`unhandledRejection` process hooks for exception capture, not UI events); acceptance is `@client`-only |
| 45 | Before Send Hook | ✅ | [n18] |
| 46 | Consent Gating | ➖ | client-side persistent per-user consent gate (`Applicability: client`); acceptance is `@client`-only; node's in-memory-only `optIn`/`optOut`/`optedOut` mechanism is a coarser, non-durable, process-wide gate distinct from the persisted per-user gate the spec describes |
| 47 | Device ID Generator | ➖ | client-side persisted anonymous/device-id bootstrap (`Applicability: client`, React-Native-specific); node never generates/persists a device id, only accepts one as an optional caller-supplied bucketing property; acceptance is `@client`-only |
| 48 | Event Batcher | ✅ | [n19] |
| 49 | Exception Event Metadata | 🟡 | [n20] |
| 50 | Feature Flag Cache | ➖ | spec's own `Applicability` is `client`-only ("the audited implementations here are the ambient caches used by client SDKs"); node has no evaluated-flag-*value* cache under any name (only a flag-*definitions* cache, a different contract — see Flag Definition Loader), which is consistent with this contract simply not applying to a server SDK rather than a partial implementation |
| 51 | Feature Flag Called Tracker | 🟡 | [n21] |
| 52 | Flag Definition Loader | 🟡 | [n22] |
| 53 | HTTP Client | 🟡 | [n23] |
| 54 | Local Feature Flag Evaluator | ✅ | |
| 55 | Persistent Storage | ➖ | client-side persistent state layer (ambient identity/cached SDK state) (`Applicability: client`); node's only storage is `PostHogMemoryStorage`, a pure in-process object with zero disk/fs I/O anywhere in `packages/node`/`packages/core`; acceptance is `@client`-only |
| 56 | Remote Config | ➖ | client-side ambient project-config bootstrap (session replay/surveys/flags config) (`Applicability` context implies client); node's `getRemoteConfigPayload()` (`client.ts:1650`) is a narrow, personal-API-key-gated, per-flag encrypted/JSON payload fetch, structurally unrelated to the broader session-replay/surveys/error-tracking config bootstrap the spec describes, none of which exists in `packages/node` |
| 57 | Retry Queue | 🟡 | [n25] |
| 58 | Session Manager | ➖ | client-side ambient session id/rotation/persistence (`Applicability: client`); real session rotation/timeout logic exists only on `PostHogCore`, unreachable from node; acceptance is `@client`-only |
| 59 | Session Replay Ingestion Controls | ➖ | browser/mobile session-replay sampling/trigger controls (`Applicability: client`); acceptance is `@client`-only |
| 60 | Session Replay Privacy | ➖ | browser/mobile DOM/screenshot masking (`Applicability: client`); no masking primitive of any kind exists in `packages/node`; acceptance is `@client`-only |
| 61 | Surveys | ➖ | browser/mobile survey display lifecycle, including the spec's new intro-screen requirement (UI-only); `packages/core/src/surveys/` exists as validation helpers but has zero references anywhere in `packages/node/src`; acceptance is `@client`-only |
| 62 | Bootstrap | ➖ | client-side cold-start flag/identity hydration from server-rendered values; `setupBootstrap()` exists only on `PostHogCore`, called only by `posthog-react-native`, zero node references; acceptance is `@client`-only |
| 63 | Session Replay Debug Properties | ➖ | `client` applicability; the spec states server SDKs observe no session timeline and attach none of these keys; `packages/node` has no replay subsystem and `PostHogBackendClient` extends the stateless base, not the replay-aware `PostHogCore` |
| 64 | MCP Analytics | 🟡 | [n26] |
| 65 | Emails | ✅ | [n27] |
| 66 | AI Datasets | ➖ | the spec's applicability is conditional — "Server SDKs **that implement** AI dataset management", with posthog-python's `posthog.ai.evaluations` as the only named reference surface. `packages/node` ships no dataset management (`grep -ril datasets packages/node/src` → nothing), so the contract does not bite. Re-scope to ❌ if the spec is ever widened to require it of every server SDK |
| 67 | AI Scorers | ➖ | same conditional applicability — "Server SDKs implementing AI scorer management"; no scorer surface in `packages/node` |
| 68 | Offline Evaluations | ➖ | same conditional applicability — "Server SDKs implementing offline evaluation uploads"; no experiment/upload surface in `packages/node`. Note this is the capability that also defines the shared app-API client for the two rows above, so all three would land together |
| 69 | Experiment Exposure | 🟡 | [n28] |
| 70 | Get Remote Config Payload | 🟡 | [n29] |
| 71 | App Actions | ➖ | `client` applicability, mobile platforms with App Intents or App Functions; the spec names iOS and Android only, and posthog-node has no capture wrapper of any kind for a system-run action |
| 72 | Identity Resolution | ➖ | `backend` applicability: the spec states plainly that "every SDK relies on this contract, and no SDK implements it", and that its scenarios cannot be run through the SDK harness at all — they are checked against ingestion |
| 73 | Session Replay Trigger Groups | ➖ | `client` applicability; no replay subsystem of any kind in `packages/node`, and `PostHogBackendClient` extends the stateless base rather than the replay-aware `PostHogCore` |
| 74 | Flag Rules V2 Local Evaluation | ✅ | |
| 75 | Workload Identity | ➖ | conditional applicability: a server SDK that loads local-evaluation definitions **MAY** offer workload identity, and posthog-node offers none (zero matches for `workloadIdentity` in `packages/node/src` or `packages/core/src`), so the contract does not bite — the same rule this file applies to AI Datasets, AI Scorers and Offline Evaluations. Re-scope to ❌ if the spec is ever widened to require it |

## Notes

### n1 — Logs (🟡 Partial)
- **Spec requires:** A `captureLog`/logger API producing OTLP-shaped log records shipped via `POST {host}/i/v1/logs`, with severity-number mapping, batching/rate-capping, gzip, and retry/413 handling.
- **SDK currently:** A complete, spec-conformant logs pipeline exists in shared `@posthog/core` — `packages/core/src/logs/index.ts` (`PostHogLogs.captureLog()`, tumbling-window rate cap, FIFO oldest-eviction overflow, persisted queue, exponential-backoff retry, 413 batch-halving) and `packages/core/src/logs/logs-utils.ts` (OTLP severity/value mapping). The transport, `PostHogCoreStateless._sendLogsBatch()`, correctly POSTs to `${host}/i/v1/logs?token=...` and gzips. **None of this is wired into `packages/node`.** A fresh grep confirms `grep -rn "captureLog\|PostHogLogs\|LogsConfig\|logsHost" packages/node/src` returns zero matches, and `packages/node/src/exports.ts:15` re-exports only `Metrics`/`MetricsConfig` from `@posthog/core`, nothing from `logs`. There is still no `public get logger()` getter on `PostHogBackendClient` analogous to the existing `public get metrics()` getter (`client.ts:598`) that wires up the sibling `PostHogMetrics` class. A Node application cannot call `captureLog` today even though the transport layer is present on every Node client instance.
- **Backwards compatibility:** Backward-compatible — instantiating `PostHogLogs` and exposing it via a new lazy getter/method on `PostHogBackendClient`, mirroring the existing `metrics` getter pattern, is purely additive.
- **Remediation:** Add a `captureLog()` method or `logger`/`logs` getter to `packages/node/src/client.ts` that constructs `PostHogLogs` against the already-present `_sendLogsBatch` transport, the same way `metrics` is wired up today.

### n2 — Traces (withdrawn — row is now ✅)
Withdrawn 2026-11-02. This cell was ❌ on 2026-10-12 (a false negative — the implementation existed
and the grep missed it), corrected to ❓ on 2026-10-19, and is now scored. It was the matrix's only
Unknown cell.

**What was evaluated.** `packages/core/src/traces/` (8,190 lines across `index.ts`, `span.ts`,
`otlp.ts`, `traceparent.ts`, `ids.ts`, `config.ts`, `context.ts`, `sanitize.ts`, `live-spans`),
wired into posthog-node at `packages/node/src/client.ts:776-791`, against
`openspec/specs/traces/spec.md` — the public span API, configuration knobs, gating, transport,
compression, queue and flush, and the error-handling/retry policy. It passes each of them:

- **Public span API.** `startSpan(name, options)` and the overloaded `withSpan` (`index.ts:217`,
  `:296-298`) plus `getActiveSpan()` (`:331`). The handle carries `setAttribute`, `setAttributes`,
  `addEvent`, `setStatus`, `recordException`, `updateName`, `traceparent()`, `tracestate()` and
  `end(endTime?)` (`span.ts:180-294`), with every mutator gated behind a `_mutable(...)` check so
  operations after `end()` no-op — the spec's idempotence requirement.
- **Configuration knobs.** All thirteen the spec names are present and resolved in `config.ts:120-140`.
  The spec's "an unusable knob value falls back" scenario is implemented literally: every numeric knob
  goes through `positiveInteger(value, DEFAULT)`, and `resolveBeforeSpanSend` (`:87-98`) filters
  non-function entries and logs how many it dropped rather than invoking or disabling them.
- **Off until configured.** `client.ts:776-779` returns `undefined` when `options.traces` is absent and
  `startSpan` falls back to `inertSpan(...)` (`:826`), so an unconfigured client returns a no-op handle
  and exports nothing.
- **Transport and compression.** `_sendTracesBatch` → `_sendOtlpBatch({path: 'traces', auth: 'bearer'})`
  (`posthog-core-stateless.ts:1878`, `:1767-1827`) posts to `${host}/i/v1/traces` with
  `Authorization: Bearer`, gzips unless `disableCompression` is set and declares `Content-Encoding:
  gzip` when it does, and measures the **uncompressed** payload against the endpoint's limit before
  spending a request or a gzip pass on a batch that cannot be accepted.
- **Error handling and retries.** `index.ts:899-996` implements the policy clause by clause: 2xx
  removes the exact batch, resets the failure count and ramps `_maxExportBatchSize` back up by one
  toward the configured max after a 413 shrink (`:921-923`); `too-large` halves the batch and drops a
  single-span batch that the endpoint still refuses (`:928-950`); `retry-later` draws jitter
  (`drawJitter()`, `utils/backoff.ts`) and installs a `RetryAfterWindow`; and the retry budget is
  charged per backoff window rather than per attempt (`_headBatchChargeableAt`, `:901`) with a
  caller-driven flush explicitly exempted — which is the spec's "honoring the endpoint costs a request
  rather than the batch" rule.

**Backwards compatibility:** n/a — Pass.

### n3 — Tracing Headers (🟡 Partial)
- **Spec requires:** `both` applicability. Request-scoped middleware extracting `X-POSTHOG-DISTINCT-ID`/`X-POSTHOG-SESSION-ID` case-insensitively; sanitize (trim/strip control chars/cap length); explicit call-site values take precedence over context; personless-capture fallback unless the caller explicitly supplied `$process_person_profile`; flag-evaluation APIs no-op/return-empty when no identity is resolvable; per-request isolation; headers never used for auth.
- **SDK currently:** Server-side consumption is real and well-tested. `packages/node/src/extensions/context/context.ts` implements genuine `AsyncLocalStorage`-based per-request isolation. `packages/node/src/extensions/tracing-headers.ts` reads headers case-insensitively (Node's `IncomingHttpHeaders` is always lowercased); `sanitizeTracingHeaderValue` strips control chars, trims, caps at 1000 chars. Two framework integrations wire this in: `express.ts` and `nestjs.ts`, both never swallowing errors. Capture precedence is correct in `_prepareEventMessage` (`client.ts:~2920-2940`): explicit `distinctId` wins over context, explicit properties win over context properties. Personless fallback (`client.ts:2934-2937`, synthesize `uuidv7()` + `$process_person_profile=false`) remains **unconditional**, executed after the property spread, so it overwrites any caller-supplied `$process_person_profile` value rather than only applying "unless the caller explicitly supplied that property" — a real, narrow, unchanged deviation. Flag-evaluation no-op-when-no-identity is correctly implemented on the modern API surface (`getAllFlags`, `getAllFlagsAndPayloads`, `evaluateFlags`, `getFeatureFlagResult` all resolve via a shared distinct-id-resolution helper and return early with no network call and no `$feature_flag_called` when unresolvable). Gap: the deprecated-but-still-shipped legacy API surface (`getFeatureFlag`, `isFeatureEnabled`) still requires `distinctId` as a mandatory positional argument with no context-fallback and no no-op path.
- **Backwards compatibility:** Backward-compatible — adding an options-overload with context-fallback to the legacy `getFeatureFlag`/`isFeatureEnabled` methods, and fixing the personless-fallback to respect a caller-supplied `$process_person_profile`, are both additive/narrowing fixes.
- **Remediation:** Add optional-`distinctId`-with-context-fallback support to `getFeatureFlag`/`isFeatureEnabled`; guard the personless-fallback assignment in `_prepareEventMessage` with a check for an already-present `$process_person_profile` property.

### n4 — Alias (🟡 Partial)
- **Spec requires:** `both` applicability. Validate inputs — both the existing distinct id and the alias target id must be present; if either is missing, drop the call with zero enqueued events and a validation warning (acceptance scenario "Alias is dropped when required identities are missing," tagged `@both`).
- **SDK currently:** `alias()`/`aliasImmediate()` (`packages/node/src/client.ts:~1050-1090`) build the correct `$create_alias` event shape for the happy path. There is still no validation of `data.distinctId`/`data.alias` for emptiness anywhere in the method (confirmed by fresh code read — no guard clause exists before `_sendPreparedEvent`). Both flow through the shared `_prepareEventMessage`, where a falsy `distinctId` is silently replaced with a synthesized `uuidv7()` and the event is enqueued anyway with `$process_person_profile: false` — rather than being dropped with a validation warning as the acceptance scenario requires. Unchanged from the previous audit.
- **Backwards compatibility:** Backward-compatible — adding an emptiness check that logs a warning and returns early is additive; it only changes behavior for a currently-malformed call that today silently mutates the distinct id instead of failing loudly.
- **Remediation:** In `alias()`/`aliasImmediate()`, validate that `data.distinctId` and `data.alias` are both present and non-empty before building the event; log a warning and return without enqueuing otherwise.

### n5 — Capture (🟡 Partial)
- **Spec requires:** `both` applicability. Enrich events with `distinct_id`/timestamp/uuid/`$lib`+`$lib_version`/super-properties/`$groups`; honor an opt-out state so capture is silently dropped with no network call; validate that `event` and `distinct_id` are non-empty; support a `before_send` hook that can mutate/drop events, with hook exceptions logged and the original message used as a fallback (not the event being dropped).
- **SDK currently:** `capture()` is fire-and-forget and never throws. Enrichment is complete and correct: `$lib`/`$lib_version`/`$is_server`, timestamp/uuid defaulting, `$groups`, `$process_person_profile=false` fallback for missing distinct id. A genuine dynamic opt-out exists (`optIn()`/`optOut()`, exposed as `enable()`/`disable()`), checked in `enqueue()`/`sendImmediate()` with silent no-op. Gaps, both reconfirmed unchanged against current code: (1) no runtime validation of `event`/`distinct_id` non-emptiness anywhere — `_warnIfInvalidCapture` (`client.ts:710-721`) only checks for string-typed `properties` or `$exception` misuse, not empty event/distinctId; a falsy `distinctId` is silently replaced with a synthesized UUID instead of triggering a validation warning; (2) `before_send` hook exceptions are not caught at the Node-specific hook-invocation site `_runBeforeSend` (`client.ts:3050-3072`, distinct from the try/catch-wrapped version in `PostHogCore` used only by browser/react-native) — an uncaught exception propagates as a rejected promise and is only caught one layer above by a generic `.catch` in `_sendPreparedEvent` (`client.ts:750-754`), which drops the entire event via `console.error` rather than falling back to the original, unmutated message as the spec requires.
- **Backwards compatibility:** Backward-compatible — adding event/distinct_id validation and fixing the before_send exception path to preserve the original message (rather than dropping) are both additive/bug-fix-shaped changes with no public signature impact.
- **Remediation:** Add non-empty validation for `event` and `distinct_id` with a logged warning on failure; wrap the Node-specific `_runBeforeSend`'s hook invocation in its own try/catch that falls back to the pre-hook message on exception, matching `PostHogCore`'s existing browser/RN behavior.
- **New this run — environment-sourced release identifier (capture spec, PR [#80](https://github.com/PostHog/sdk-specs/pull/80)):** the capture spec now requires a server SDK that can read its environment to resolve `POSTHOG_RELEASE_ID` once at construction and stamp `$release_id` **on the shared event path**, so ordinary captures, `alias`, `group_identify` and person-property events all carry it. posthog-node reads the variable correctly — `CoreErrorTracking.getInjectedReleaseId()` (`packages/core/src/error-tracking/release.ts`) trims it, treats blank as unset, and prefers it over the injected `globalThis._posthogReleaseId` bundle global — but it is only applied on the **exception** paths: `packages/node/src/extensions/error-tracking/index.ts:57-61` and `packages/node/src/extensions/sentry-integration.ts:158`. `grep -rn '\$release_id' packages/core/src/posthog-core-stateless.ts packages/node/src/client.ts` returns nothing, so an ordinary `capture()`, `alias()`, `groupIdentify()` or `identify()` event carries no `$release_id` at all. It is also read per-event rather than once at construction, and (unlike posthog-python) there is no minimized-`$feature_flag_called` allowlist question to answer because the property never reaches that event either.
- **Remediation (release id):** resolve the release id once in the client constructor and stamp it with a `setdefault`-equivalent in the shared event-preparation path in `packages/core/src/posthog-core-stateless.ts`, before `beforeSend`, instead of only in the two error-tracking call sites; keep it out of `$set`/`$set_once`/`$group_set`.

### n6 — Capture AI (closed 2026-12-21 — now ✅ Pass)

The single gap this note carried — a client-level `privacyMode` option that the type declared but
no constructor ever read, so only the per-call `privacyMode` argument redacted — is fixed at
`8d484afb`: `client.ts:557` declares `public readonly privacyMode: boolean` and `:682` assigns it
from the normalized options. The capture-ai changes of this cycle were checked at the same time
and are implemented (learned event cap, content removal rather than a drop on oversize); see the
[2026-12-21 re-audit](#2026-12-21-re-audit). Retained for history; the row carries no note.

### n7 — Capture Exception (🟡 Partial, upgraded from ❌)
- **Spec requires:** Correctly-ordered `$exception_list`/stack frames and preserved (not synthesized) stack traces. **Changed this run:** sdk-specs PR [#103](https://github.com/PostHog/sdk-specs/pull/103) made the exception list canonical — `$exception_list[0].type`/`.value` are now the source of truth and "legacy top-level `$exception_type` and `$exception_message` properties are not required for standard capture paths" — and deleted the flat-property assertions from the acceptance scenario.
- **SDK currently:** Two of the previous note's four findings are resolved. (1) The flat-property finding is **withdrawn**: the spec no longer requires `$exception_type`/`$exception_message`, and posthog-node's `buildFromUnknown` returning only `$exception_list`/`$exception_level` (`packages/core/src/error-tracking/error-properties-builder.ts:41-56`) is now the conformant shape. (The Sentry adapter still emits the flat pair at `packages/node/src/extensions/sentry-integration.ts:144-145`, which the spec explicitly permits for compatibility.) (2) Nested `.cause` entries are **no longer hardcoded to `handled: true`** — `convertToExceptionList` (`error-properties-builder.ts:119-145`) now emits nested entries with `type: 'chained'`, a relationship `source`, `exception_id`/`parent_id` linkage and **no `handled` at all**, which is what the metadata spec asks for. Ordering, stack parsing and source-context handling were re-verified and remain correct. Still open: `$exception_level` is a hardcoded literal `'error'` for every path (`error-properties-builder.ts:54`), including the `uncaughtException` boundary that `autocapture.ts` lets terminate the process, where the spec's boundary table says `fatal`; and caller-supplied `additionalProperties` are still spread **after** the SDK-canonical properties in `ErrorTracking.buildEventMessage` (`packages/node/src/extensions/error-tracking/index.ts:66-71`), so an application property bag can overwrite `$exception_list`/`$exception_level`.
- **Backwards compatibility:** Needs deprecation path — both remaining items change event payloads that downstream dashboards/alerts may read in their current form, and posthog-node ships no deprecation warning for the reserved-key override today (posthog-python does, which is the model to copy).
- **Remediation:** Derive `$exception_level` from the capture boundary (the uncaught/terminating listeners in `autocapture.ts` already know they are terminating and already pass a typed `mechanism`, so the level can ride the same channel) instead of a literal; and reserve the `$exception_*` keys against the caller's property bag in `buildEventMessage`, warning on override for one minor release before ignoring them. Full detail under [n20].

- **2026-11-23, third gap added on new spec text, status unchanged.** `openspec/specs/capture-exception/spec.md`, "Synthesized stacks stop at the application call site" ([#224](https://github.com/PostHog/sdk-specs/pull/224)), requires a synthesized stack to end at the application frame that called the public exception-capture API, with none of the SDK's own capture-path frames after it; the requirement names `@posthog/node` as a known gap. Confirmed at `ffdb355c`: the synthetic `Error` for an input with no usable stack is built inside the SDK's capture method and only the message line is skipped, so that method's frame is the last frame of the stack. Backward-compatible — it changes only synthesized stacks, where the trailing SDK frame is noise in grouping today.

### n8 — Debug (✅ Pass)
- Spec's own applicability line says `client`, and the acceptance file (`acceptance/public/debug.feature`) is tagged `@client` throughout with no scenario-level override. However, posthog-node genuinely implements the exact behavior the spec describes: `debug(enabled: boolean = true): void` is explicitly overridden at `packages/node/src/client.ts` (calls `super.debug(enabled)` then forwards to the feature-flag poller), building on `PostHogCoreStateless.debug()` (installs/removes a wildcard `on('*', ...)` internal-event logger with no capture/network side effects). This mechanically satisfies all 3 acceptance scenarios. Recorded as ✅ (implemented beyond the spec's own stated `client` scope) rather than ➖, since the contract genuinely exists and works.

### n9 — Flush (🟡 Partial — rewritten 2026-12-21)
- **Spec requires:** `both`. No-op on an empty queue with no network call; bypass batching intervals and drain immediately; on delivery failure the failed batch must remain queued for a later retry, not silently dropped. Plus, since [#309](https://github.com/PostHog/sdk-specs/pull/309), a server SDK that uses a natural-exit hook must bound it with one shared deadline, must not hold the process open, must keep the client working where the process can continue past the hook (Node's `beforeExit`), and must never fail the app.
- **SDK currently:** `flush()` is correctly a no-op on an empty queue and drains the whole queue across as many sequential batches as needed. **The natural-exit half is met in full** — `packages/node/src/flush-on-exit.node.ts` installs one `beforeExit` listener shared through a `globalThis` symbol, computes a single `EXIT_FLUSH_TIMEOUT_MS = 5000` deadline for every live client, holds clients weakly, removes the listener when the last client is forgotten, and leaves the client running because `beforeExit` is not final. **The retention half is still partly open, and is no longer latent.** `POSTHOG_CAPTURE_MODE` is gone and capture always uses capture v1 (`client.ts:1180-1186`), so the v1 lane is the only path. That lane now requeues what the sender hands back: it sends with `keepUnsent: true` and calls `this.requeue(unsent)` (`packages/node/src/capture-lane/lane.ts:380-403`), which covers a network failure or an aborted send — the common outage. It does **not** pass `onDeferred`, and in `V1CaptureSender.send` the branch that returns events the server asked to resend is gated on exactly that hook: `onDeferred && (tooLarge || (isLastAttempt && RETRYABLE_STATUSES.has(status)))` (`packages/core/src/capture-v1/sender.ts:313-317`). Without it, a batch whose **final** attempt gets a retryable HTTP status — 429, 500, 502, 503, 504 — falls through to `surfaceBatchFailure` and the send resolves with `[]`, so the lane counts every event as sent and drops it. A proxy or an ingest endpoint returning 503 for longer than the retry budget (3 retries by default, waits starting at 100 ms) therefore loses the batch, where a network-level outage of the same length would not.
- **Backwards compatibility:** Backward-compatible. `onDeferred` already exists on the sender and already returns the events unreported; passing it from the lane turns a silent drop into a requeue. The queue is bounded (`maxQueueSize`, default 10000, oldest-dropped-first with an `'error'` emit), so adding this cannot grow memory without bound.
- **Remediation:** Pass an `onDeferred` handler from `CaptureLane` alongside `keepUnsent`, requeue the events it returns, and honour its `retryAfterMs` as the lane's next-flush wait. The `tooLarge` signal it also carries gives the lane the batch-halving it currently gets only from the core route.

### n10 — Evaluate Flags (🟡 Partial, downgraded from ✅ on new spec text)
- **Spec requires:** Unchanged for everything the previous ✅ rested on. The requirement this row now fails is **negative-knowledge retention**: an SDK with a successful local-definition refresh lifecycle SHALL remember that a requested key was absent from both the loaded definitions and a clean remote fallback, in a finite-capacity in-memory store cleared on each successful refresh, and SHALL coordinate concurrent probes for the same key.
- **SDK currently:** The snapshot API itself remains one of the better ones in this matrix and is unchanged in substance: `packages/node/src/feature-flag-evaluations.ts` returns a frozen point-in-time snapshot with silent payload reads, lazy `$feature_flag_called` on value/enablement reads, key enumeration that does not count as access, and in-memory `only(...)`/`onlyAccessed(...)` filtering. Its `isEnabled` also now takes a caller default (see [n13]). The gap is the missing negative knowledge: `grep -rniE 'missingKey|negativeKnowledge|inFlight' packages/node/src` over non-test source finds no missing-key store, no definitions generation counter and no in-flight probe map, so a requested-but-absent key re-probes `/flags` on every call for the process's lifetime.
- **Backwards compatibility:** Backward-compatible — a bounded missing-key set keyed to the definitions generation plus a per-key in-flight promise map is additive and changes no public surface.
- **Remediation:** Add the store next to the existing definitions poller so a successful refresh clears it, consult it before the remote probe, and dedupe concurrent probes for the same key through a promise map. posthog-node is the sixth server SDK checked against this requirement and the sixth to lack it (php, ruby, go, dotnet, python, node).

**Re-verified 2026-11-02 at `8c832754` — the new #111 requirement is met; the pre-existing gap stands.**
sdk-specs [#111](https://github.com/PostHog/sdk-specs/pull/111) added "Snapshot feature flag event
control", and posthog-node already satisfies it: `isEnabled(key, {defaultValue, sendFeatureFlagEvents})`
and `getFlag(key, {sendFeatureFlagEvents})` (`packages/node/src/feature-flag-evaluations.ts:143`,
`:167`) take the per-read option and pass it to `_recordAccess`, which resolves it against the
client-level default through `this._host.resolveSendFeatureFlagEvents(...)` (`:301-306`) — exactly the
decision order the requirement specifies. The payload accessor (`:184`) correctly takes no option. The
row stays 🟡 **only** for the missing negative knowledge: `grep -rniE "missingKey|negativeKnowledge|
inFlight" packages/node/src packages/core/src` (non-test) still finds no missing-key store, no
definitions generation counter and no in-flight probe map — the only `inFlight` hits are the unrelated
pending-request set in `packages/node/src/emails/emails.ts`. **posthog-java now implements this**
(see [posthog-java.md#n27](posthog-java.md)), so it is no longer a uniform server-SDK gap and there is
a first-party reference for the fix.

### n11 — Group Identify (🟡 Partial)
- **Spec requires:** `both` applicability. Validate that `groupType`/`groupKey` are present and non-empty; drop the call with zero enqueued events and a validation warning otherwise (acceptance scenario "Group identify requires type and key," tagged `@both`).
- **SDK currently:** `groupIdentify()`/`groupIdentifyImmediate()` (`client.ts:2278-2340`) correctly build the `$groupidentify` event with `$group_type`/`$group_key`/`$group_set`, matching the happy-path scenario, including the documented synthetic-distinct-id fallback (`` `$${groupType}_${groupKey}` ``) when `distinctId` is omitted. Fresh read of both methods confirms **there is still no validation** of `groupType`/`groupKey` presence/emptiness — a call with a missing or empty `groupKey` still builds and enqueues a `$groupidentify` event with `$group_key: undefined`, contradicting the acceptance scenario's "no event should be enqueued" requirement. Unchanged from the previous audit.
- **Backwards compatibility:** Needs deprecation path — adding a drop-on-missing-key check changes behavior for any caller currently getting an event enqueued with a falsy/empty type or key; recommend rolling out as a warning first, then dropping in a later minor/major release.
- **Remediation:** Add presence/emptiness validation on `groupType`/`groupKey` in `groupIdentify()`/`groupIdentifyImmediate()`, logging a warning and returning without enqueueing when either is missing/empty.

### n12 — Identify (🟡 Partial)
- **Spec requires:** `both` applicability. `distinct_id` must be present and non-empty; if missing, drop the call silently with no identity event enqueued (acceptance scenario "Identify validates distinct id," tagged `@both`). Spec's new anonymous-to-identified `$set`-transition scenario is explicitly a client-side concept.
- **SDK currently:** `identify()`/`identifyImmediate()` (`client.ts:922-978`) build the correct `$identify` event shape (`$set`/`$set_once`/passthrough `$anon_distinct_id` handling matches spec, with no auto-stamped anonymous id since server SDKs hold no ambient identity). The new anon-to-identified scenario is confirmed tagged `@client` only in `identify.feature` (immediately preceding "Client identify changes the current distinct id..."), with no `@server` counterpart, matching spec.md's explicit statement that server SDKs infer no anonymous id — correctly out of scope for Node, not a regression. **Unchanged defect:** no runtime validation of `distinctId` emptiness — traced the full path `identify()` → `_prepareEventMessage` (`client.ts:2924,2934-2937`): a falsy `distinctId` is silently replaced with a synthesized `uuidv7()` (plus `$process_person_profile: false`) and the event is still enqueued, rather than being dropped with a validation warning. A whitespace-only distinctId (`'   '`) is worse — truthy in JS, so it passes through completely unvalidated as the literal `distinct_id`.
- **Backwards compatibility:** Backward-compatible for an empty/undefined guard; Medium risk if extended to whitespace-only strings, since some callers may rely on the current fallback-UUID behavior (designed for anonymous captures) — recommend logging a warning first before hard-dropping.
- **Remediation:** Add a presence/emptiness (and ideally whitespace-trim) check on `distinctId` in `identify()`/`identifyImmediate()` before calling `_sendPreparedEvent`, logging a validation warning and returning without enqueuing. (Same fix pattern as n4/n11 — recommend addressing all three identity-linking methods together, since they share one root cause in `_prepareEventMessage`.)

### n13 — Is Feature Enabled (🟡 Partial, upgraded from ❌)
- **Spec requires:** Hard `SHALL`, `@both`, no server carve-out: the SDK accepts a caller-supplied boolean default and returns it whenever the flag has no value; a flag with any present value always wins over the default.
- **SDK currently:** **The designated successor now satisfies the requirement.** `FeatureFlagEvaluations.isEnabled(key, options)` (`packages/node/src/feature-flag-evaluations.ts:127-130`) takes `{ defaultValue?: boolean }` and returns `flag?.enabled ?? options.defaultValue ?? false`, so a present value — including `false` — wins and a caller default applies only to a missing flag, exactly as specified; the doc comment above it states the contract explicitly. The legacy `isFeatureEnabled(key, distinctId, options?)` on the client still has no `defaultValue` in its options and still returns `undefined` for an undetermined flag. This is the same shape as posthog-python's upgrade in the previous cycle: the legacy getter is unfixed, but the API the spec names as its replacement is compliant, so the capability is reachable rather than absent.
- **Backwards compatibility:** Backward-compatible — adding `defaultValue?: boolean` to the legacy method's options object is a purely additive optional parameter.
- **Remediation:** Either add `defaultValue?: boolean` to `isFeatureEnabled`'s options for parity, or document `evaluateFlags(...).isEnabled(key, { defaultValue })` as the supported way to get a caller default and mark the legacy getter deprecated.

### n14 — Register / Unregister (🟡 Partial, both contracts)
- **Spec requires:** Spec's own `## Applicability` says `client`, and the acceptance files (`register.feature`, `unregister.feature`) carry a file-level tag `@public @canonical_behavior @acceptance @register @client` (resp. `@unregister @client`) with no per-scenario override — unambiguously scoping the "persist across restart" acceptance scenario to client SDKs only. Requires: merge properties into a persistent super-properties store; persist to local storage so it survives app restarts; affect future event enrichment unless overridden per-call; unregister removes a single property and is a no-op if the property doesn't exist.
- **SDK currently:** posthog-node genuinely implements both: `register(properties): Promise<void>` and `unregister(property): Promise<void>` on `packages/core/src/posthog-core-stateless.ts:1091-1106`, inherited unmodified by `PostHogBackendClient`. `register` merges into `this.props` and persists via `setPersistedProperty`; `_prepareEventMessage` merges `this.props` into every outgoing event, with per-call properties correctly overriding registered ones. Both are tested and functionally correct for the in-process lifetime of a client, but still neither is part of the documented `IPostHog` public interface (`packages/node/src/types.ts`, confirmed no `register`/`unregister` members exist there) — real-but-undocumented functionality. Node's default storage is still `PostHogMemoryStorage` — pure in-memory, zero disk/fs persistence — so a process restart loses all registered properties. Since the acceptance scenario asserting cross-restart persistence is `@client`-only, Node is technically out of scope for that specific scenario; the residual issue is narrower than a hard compliance failure — it's an API-surface/documentation-hygiene gap (undocumented but reachable methods with surprising in-memory-only semantics for anyone who assumes register/unregister durability from other SDKs' docs).
- **Backwards compatibility:** Backward-compatible — documenting `register`/`unregister` in the public `IPostHog` interface is additive; adding an optional disk-backed storage adapter for cross-restart durability would also be additive (opt-in), not a default-behavior change.
- **Remediation:** Add `register`/`unregister` to the documented `IPostHog` interface in `packages/node/src/types.ts`; if cross-restart durability is desired, document that it requires supplying a custom persistent `PostHogStorage` implementation, since the default in-memory storage cannot satisfy it.

- **2026-12-21, one more gap on new spec text.** `openspec/specs/register/spec.md`'s new requirement **Setup-seeded super properties share the register store** ([#245](https://github.com/PostHog/sdk-specs/pull/245)) says that on a server SDK exposing runtime `register()`, super properties supplied in setup configuration SHALL be written into the same store, with a later `register()` overwriting a seeded key and `unregister(key)` removing it. posthog-node has no setup-time `superProperties` at all (see [n30](#n30)), so there is nothing to seed and the requirement is unmet at its source rather than in the store, which behaves correctly for everything that does reach it. Backward-compatible; the fix is the one [n30](#n30) names, and it closes this half automatically.

### n15 — Set/Reset Person/Group Properties For Flags (❌ Fail, all four contracts)
- **Spec requires:** Each of these four specs' own `## Applicability` line says `client` ("Server SDKs usually take person/group properties directly on each flag-evaluation call instead of maintaining a persistent local override store"). However, all four acceptance feature files (`set-person-properties-for-flags.feature`, `set-group-properties-for-flags.feature`, `reset-person-properties-for-flags.feature`, `reset-group-properties-for-flags.feature`) are tagged `@both` on the feature line *and on every individual scenario*. Per this audit's acceptance-precedence convention, these are in-scope, not N/A.
- **SDK currently:** `grep -rn "setPersonPropertiesForFlags\|setGroupPropertiesForFlags\|resetPersonPropertiesForFlags\|resetGroupPropertiesForFlags"` across `packages/node/src` and `packages/core/src` still returns zero matches. These four methods exist only on the client-only `PostHogCore` base class, which `PostHogBackendClient` does not extend. Node's only mechanism remains per-call `personProperties`/`groupProperties` kwargs on `getFeatureFlag`/`getAllFlags`/etc. — a fundamentally different, non-persistent mechanism.
- **Backwards compatibility:** Backward-compatible — a new opt-in stateful override store (e.g. instance- or `AsyncLocalStorage`-context-scoped, mirroring the existing tracing-headers context pattern) consulted as a default merged with explicit per-call `personProperties`/`groupProperties`, would be purely additive.
- **Remediation:** Add `setPersonPropertiesForFlags()`/`setGroupPropertiesForFlags()`/`resetPersonPropertiesForFlags()`/`resetGroupPropertiesForFlags()` on the Node `PostHog` client, backed by an instance- or context-scoped override store consulted by all flag-evaluation call sites. Also worth flagging upstream to sdk-specs maintainers: all four specs' `Applicability: client` prose and their acceptance files' `@both` tagging are inconsistent and should be reconciled.

### n16 — Set Person Properties (✅ Pass, beyond stated scope)
- Spec's own `## Applicability` says `client` explicitly, and the acceptance file is `@client`-only with no scenario override. Unlike posthog-python, posthog-node genuinely built a matching method: `setPersonProperties({ distinctId, properties, propertiesOnce })` builds `$set`/`$set_once` and calls `capture({ event: '$set', ... })`, with an explicit empty-guard matching the spec's "Empty person property updates do not crash" requirement precisely. Recorded as ✅ rather than ➖ since the contract is genuinely implemented and functioning.

### n17 — Shutdown (🟡 Partial)
- **Spec requires:** `@both`. Flush pending events, stop workers permanently, reject/no-op future captures, be idempotent, not crash on delivery failure. **New spec-text correction:** Promise-based SDKs SHOULD *resolve* (not reject) on shutdown-timeout, logging a critical diagnostic instead of throwing an unhandled rejection that could crash the host process; reject is still permitted for other unrecoverable flush failures.
- **SDK currently:** The timeout-resolves-not-rejects correction is **already fully satisfied** and was the reason the spec text itself was corrected (per posthog-js#4506) — no code change was needed here. `PostHogCoreStateless._shutdown` races `doShutdown()` against a timeout via `raceWithTimeout` (`packages/core/src/utils/index.ts:97-121`); the timeout branch calls the `onTimeout` callback (which never throws) and then always `resolve()`s, so `Promise.race` settles as a resolution — `shutdown()`'s returned promise resolves on timeout, never rejects. `posthog-core-stateless.ts` logs `this._logger.critical('Timeout while shutting down PostHog. Some events may not have been sent.', {...})` inside that same `onTimeout` callback — `critical` always writes to `console.error` unconditionally, satisfying "logging a critical diagnostic." Genuine unrecoverable errors (non-fetch exceptions in `doShutdown()`'s catch block) are still rethrown, correctly preserving "reject is still permitted for other unrecoverable flush failures." The rest of the contract holds: flush-then-close ordering, idempotency via a `shutdownPromise` guard with a warning log on concurrent re-entry, permanent worker-stop (flush timer cleared, feature-flag poller stopped via `stopPoller()`), the feature-flag-called dedupe tracker explicitly cleared in a `finally` block (`client.ts`, `this.distinctIdHasSentFlagCalls = {}`), and delivery failures during final flush absorbed via `logFlushError()` rather than crashing. **Unchanged gap:** post-shutdown `capture()` calls are still **not** rejected or no-op'd — fresh reads of `wrap()`, `enqueue()`, and `sendImmediate()` in `posthog-core-stateless.ts` confirm no `_isShutdown`/`isShutdown`/`closed` guard exists anywhere in core or node; only `disabled`/`optedOut`/queue-size checks are present. A `capture()` call issued after `shutdown()` resolves silently re-populates the persisted queue and can even re-arm the flush timer that shutdown just cleared, directly contradicting the acceptance scenario "Shutdown flushes queued events and disables future work," which requires that no event be enqueued after shutdown.
- **Backwards compatibility:** Backward-compatible — adding an `_isShutdown` guard checked in `wrap()`/`enqueue()` (mirroring the existing `disabled` check) that silently no-ops future `capture()` calls after shutdown completes is additive; post-shutdown capture calls are already undocumented/unsupported usage.
- **Remediation:** Add a shutdown-state check to `enqueue()`/`sendImmediate()`, alongside the existing `disabled`/`optedOut` checks, that silently drops calls made after `shutdown()` has completed.

**Re-verified 2026-11-02 at `8c832754` — new spec text, verdict unchanged.** sdk-specs
[#135](https://github.com/PostHog/sdk-specs/pull/135) requires that a shutdown timeout bound the whole
teardown drain, that the SDK stop rather than start another flush once the budget is gone, that it
return normally, and that the stop be reported once. `_shutdown(shutdownTimeoutMs = 30000)`
(`packages/core/src/posthog-core-stateless.ts:2018-2073`) does all four: `raceWithTimeout` bounds the
whole `doShutdown()` drain, the timeout callback sets `hasTimedOut` which breaks the re-flush loop
before another `flush()` starts, the race resolves rather than rejects, and the single
`logger.critical('Timeout while shutting down PostHog…')` is the one report. The requirement's
SHOULD-tier clause — check the remaining budget before each further delivery attempt *within* a flush,
including a retry — is **not** met: `flush()` is not budget-aware, and `retriable()`
(`packages/core/src/utils/index.ts:88-109`) waits a fixed `retryDelay` with no deadline check. The row
stays 🟡 on the pre-existing finding (no post-shutdown capture guard) with this as a second, SHOULD-tier
observation.

### n18 — Before Send Hook (✅ Pass)
- Spec requires `both` applicability: a `beforeSend(event) -> event | null` hook run after event assembly and before enqueue; supports multi-hook chaining, stopping on a drop; hook exceptions must not crash the caller. Node exceeds the baseline: `_beforeSend?: BeforeSendFn | BeforeSendFn[]` (`packages/core/src/posthog-core.ts`) accepts either a single function or an array. `_runBeforeSend()` on `PostHogCore` threads `result = fn(result)` through each hook in order, stops immediately on a falsy/null return, and wraps each hook call in its own try/catch that logs the error and falls back to the last good `result`. Note: this class (`PostHogCore`, used by browser/react-native) is architecturally distinct from the Node-client-specific `_runBeforeSend` referenced in n5, which lacks the same per-hook try/catch — see n5 for that separate deviation in the Node capture path specifically. The `before-send-hook` capability itself, as exercised through the shared core event-assembly path, is fully spec-conformant and tested (`before-send-hook.feature`, `@both`, 3 scenarios).

### n19 — Event Batcher (✅ Pass, with one minor gap)
- **Spec requires:** `both`. Accumulate events; flush at count threshold or interval timer; preserve FIFO order; explicit flush drains immediately; optionally ("some SDKs") shrink the batch and retry on HTTP 413.
- **SDK currently:** Defaults `flushAt=20`/`maxBatchSize=100`/`flushInterval=10000ms` in core, with Node overriding `maxQueueSize=10000`/`flushInterval=5000ms`. Count-threshold and interval-timer flushing both correctly implemented. FIFO batch slicing with multi-batch drain per flush call verified. 413 adaptive batch-size shrink-and-retry is implemented for the v0 pipeline (`posthog-core-stateless.ts:1604-1615`, halves `maxBatchSize` and retries without persisting the queue removal) — but **v1's sender still has no equivalent**: `RETRYABLE_STATUSES = new Set([408, 500, 502, 503, 504])` (`capture-v1/sender.ts:20`) omits 413 entirely, so it's immediately terminal in v1 with no shrink-and-retry. Since the spec explicitly frames 413-shrink-retry as optional ("some SDKs"), this asymmetry between v0 (default) and v1 (opt-in) is a minor deviation, not a hard violation — scored Pass overall.
- **Backwards compatibility:** Backward-compatible — adding 413-shrink-and-retry to `V1CaptureSender` mirroring the existing v0 behavior is additive.
- **Remediation:** Low priority given the spec frames this as optional; if pursued, port the v0 413-shrink-and-retry logic to `capture-v1/sender.ts`.

### n20 — Exception Event Metadata (🟡 Partial, upgraded from ❌)
- **Spec requires:** `both`. Every entry carries a `mechanism`; linkage via `mechanism.exception_id`/`parent_id` with a canonical relationship `source`; `handled`/`synthetic` serialized only when known and never invented; a capture category and a concrete `$exception_source` from capture-boundary knowledge; `$exception_level` per the boundary table (`fatal` for a boundary expected to terminate); and application property bags MUST NOT override SDK-owned `$exception_list`, `$exception_level`, `$exception_source` or `$debug_images`.
- **SDK currently:** The envelope was rebuilt in `@posthog/core` since the last audit and most of the previous ❌ findings are closed. `packages/core/src/error-tracking/types.ts:46-52` now declares `exception_id`, `parent_id` and `synthetic` on `Mechanism`, and `convertToExceptionList` (`error-properties-builder.ts:119-145`) assigns them depth-first: the outermost entry keeps the supplied `mechanism.type` (defaulting to `generic`) with `handled` serialized when it is a real boolean and omitted when the caller passed an explicit non-boolean, while every nested entry gets `type: 'chained'`, the relationship `source`, its own `exception_id`, a `parent_id`, and — correctly — **no inherited `handled`**. The uncaught boundaries supply real metadata rather than defaults: `packages/node/src/extensions/error-tracking/autocapture.ts:88-93` and `:155-160` pass `{ type: 'onuncaughtexception' | 'onunhandledrejection', handled: false }`. `synthetic` is carried from the coercer rather than hardcoded (`error-properties-builder.ts:72-73`, `:132`, `:138`).
  Three gaps remain, and they are the same three as posthog-js's row (shared `@posthog/core` code, so this is one defect surface inherited twice, not two independent ones):
  1. **`$exception_source` is never set** — `grep -rn '\$exception_source' packages/core/src packages/node/src` returns zero non-test hits, so no `node.process_uncaught_exception`-style concrete source is ever emitted even though the listeners know exactly which boundary they are.
  2. **`$exception_level` is a hardcoded literal `'error'`** (`error-properties-builder.ts:54`) on every path, including the `uncaughtException` boundary that terminates the process, where the spec's table says `fatal`.
  3. **The caller's property bag still wins.** `ErrorTracking.buildEventMessage` (`packages/node/src/extensions/error-tracking/index.ts:66-71`) returns `{ ...exceptionProperties, ...properties }`, so `additionalProperties` can overwrite `$exception_list` and `$exception_level` — the behavior the requirement forbids, with no deprecation warning (posthog-python ships one).
- **Backwards compatibility:** Mixed. Adding `$exception_source` is **Backward-compatible** (additive, and the boundary data already exists at the call site). Deriving `$exception_level` and reserving the `$exception_*` keys against the caller's bag both **Need a deprecation path** — each changes a payload shape consumers may read today, and the reserved-key change removes an override some callers may be using.
- **Remediation:** (1) Thread a concrete `$exception_source` from the uncaught/unhandled-rejection listeners and framework middleware through the existing typed `EventHint`/`mechanism` channel. (2) Let the same channel carry a level so a terminating boundary reports `fatal`, defaulting to `error` elsewhere. (3) In `buildEventMessage`, reserve `$exception_list`/`$exception_level`/`$exception_source`/`$debug_images` against `additionalProperties`, warning for one minor release before ignoring them. Because the builder lives in `@posthog/core`, fixing (1) and (2) there closes the matching posthog-js and posthog-react-native gaps at the same time.

### n21 — Feature Flag Called Tracker (🟡 Partial)
- **Spec requires:** Dedup `$feature_flag_called` by `(flag, value, distinct_id, normalized groups)`; bounded/incremental eviction (capacity pressure SHOULD NOT clear the entire tracker); clear on shutdown; minimal-event mode gated by `has_experiment===false`, with an allowlist including 10 session-attribution properties while still excluding `$referrer`.
- **SDK currently — allowlist sub-item remains fully compliant:** the canonical allowlist lives in shared `packages/core/src/featureFlagUtils.ts` (`MINIMAL_FLAG_CALLED_EVENT_CAMPAIGN_PROPERTIES` + `MINIMAL_FLAG_CALLED_EVENT_PROPERTIES`), confirmed unchanged: all 10 required session-attribution properties present, `$referrer` explicitly excluded, plus 14 additional click-id parameters beyond spec. `packages/node/src/client.ts` imports and calls `minimizeFlagCalledEventProperties` directly from `@posthog/core` — the same constant `packages/browser` consumes, so node inherits this for free.
- **Gap — capacity eviction is still a full clear, not incremental:** fresh read confirms `client.ts:2207-2208` still does `if (Object.keys(this.distinctIdHasSentFlagCalls).length >= this.maxCacheSize) { this.distinctIdHasSentFlagCalls = {} }` (`MAX_CACHE_SIZE = 50_000`). This directly violates the spec's requirement that capacity pressure SHOULD NOT clear the entire tracker — at scale, hitting the cap floods analytics with a burst of duplicate `$feature_flag_called` events for every active user simultaneously. (The separate full clear inside `_shutdown()` is correct, since shutdown is an explicit lifecycle boundary, not capacity pressure.) Dedup key construction and shutdown-time clearing both remain correct.
- **Backwards compatibility:** Backward-compatible — swapping the full-clear for an LRU/bounded map with incremental eviction changes no public API.
- **Remediation:** Replace `distinctIdHasSentFlagCalls`'s capacity handling with incremental LRU eviction (e.g. a `SizeLimitedDict`-style structure, as posthog-python already uses for the same purpose).

- **2026-11-23, second gap added on new spec text.** `openspec/specs/feature-flag-called-tracker/spec.md`, "Flag definition identity on flag-called events" ([#168](https://github.com/PostHog/sdk-specs/pull/168)), requires `$feature_flag_id` **and** `$feature_flag_version` on a locally evaluated read, taken from the local definition that produced the value, and names posthog-node's gap explicitly. Confirmed at `ffdb355c`: the local-evaluation branch of the single-flag read sets `flagId = flag.id` only (`packages/node/src/client.ts:2259`), leaving `flagVersion` at its `undefined` initializer (`:2238`); only the remote branch fills both (`:2317`). The property is then omitted from the event (`:2368`). Backward-compatible — the local definitions already carry a version, so reading it adds a property that is absent today and suppresses nothing. Same fix should set it on the snapshot record, which the spec notes hardcodes `version: undefined` for a locally evaluated flag.

### n22 — Flag Definition Loader (🟡 Partial)
- **Spec requires:** Loader fetches and caches flag/cohort/group-type-mapping definitions for local evaluation; on a refresh failure, stale definitions are retained (not discarded) and a refresh-failure warning is recorded, without disrupting in-flight local evaluation.
- **SDK currently:** `_loadFeatureFlags()` (`packages/node/src/extensions/feature-flags/feature-flags.ts:883-976`) correctly retains stale definitions on failure — the `default:` branch of its response-status `switch` (lines 968-971) does a bare `return` without calling `updateFlagState`, so existing cached flags are never overwritten by a failed refresh. **However, this default branch also never records any refresh-failure diagnostic** — no `onError?.()` call, no `console.warn`/`this._logger`/`this.onError` invocation of any kind — for any status code other than 401/403/429 (which route through a thrown `ClientError` caught and forwarded to `onError` at lines 973-976). A 503 (or 500, or any other non-explicitly-handled status) — a realistic and common transient failure mode — silently falls through with zero observability, directly failing the acceptance scenario "Loader keeps stale definitions when refresh fails," which explicitly requires that "the SDK should record a flag definition refresh warning" in addition to retaining stale data. This is a newly-identified gap not flagged in the previous audit (which rated this row ✅).
- **Backwards compatibility:** Backward-compatible — adding a warning log call to an already-silent failure branch has no API impact.
- **Remediation:** In the `default:` branch of `_loadFeatureFlags()`'s response-status switch, add a `this._logger.warn(...)` (or `this.onError?.(...)`) call recording the unexpected status code before returning, so refresh failures are observable without changing the stale-data-retention behavior.

- **2026-11-23, second gap added on new spec text.** `openspec/specs/flag-definition-loader/spec.md`, "Awaiting a manual definition refresh" ([#229](https://github.com/PostHog/sdk-specs/pull/229)), says a refresh surface that can report an outcome SHALL report the failure that kept the fetched definitions from being published and SHALL NOT report success for it. The spec names posthog-node: `reloadFeatureFlags()` returns a promise that resolves after a failed refresh as well as a successful one, with an unauthorized, forbidden, rate-limited or undecodable response passed only to `onError` and a quota-limited or server-error response not reported at all. That is the same `default:` branch this note already covers, read through the promise rather than through logging, and it is consistent with what is in the code at `ffdb355c`. Backward-compatible — rejecting the promise on a failed refresh is observable only to callers that await it, and the SDK already keeps the stale definitions either way.

- **2026-12-21, re-confirmed and bounded.** The silent `default:` branch this note is about is unchanged at `8d484afb` (`feature-flags.ts:1536-1539`: a bare `return` with the comment "Something else went wrong, or the server is down", no logger call and no `onError`), and so is the promise half — `loadFeatureFlags` resolves after it, so `reloadFeatureFlags()` still reports success for a refresh that published nothing. **Both of this cycle's additions to the spec are met, so the row's gap is exactly the one above and no wider.** Definition polling bounds ([#323](https://github.com/PostHog/sdk-specs/pull/323)): `featureFlagsPollingInterval` is 30 seconds by default, raises a value below 5000 ms (including a negative one) to the minimum with a warning, caps at the longest `setTimeout` delay, and treats `0` or `null` as disabled with a startup warning. Snapshot timezone retention ([#305](https://github.com/PostHog/sdk-specs/pull/305)): the feed's top-level `timezone` is read only when it is a string (`:1500-1502`), kept with the snapshot (`:69`, `:1156`), round-tripped unchanged through an external cache provider in a top-level `timezone` field (`cache.ts:32-36`), and cleared when a snapshot without one replaces it (`:1455`).

### n23 — HTTP Client (🟡 Partial)
- **Spec requires:** Native HTTP client injectable/replaceable; ingestion requests include token; gzip; non-2xx/3xx failures reported without throwing to capture callers; a feature-flag-evaluation retry policy: retry only on transport failures or HTTP 502/504, default budget of exactly 1 retry (2 total attempts), exponential backoff starting at 300ms and doubling to 600ms for the second retry.
- **SDK currently:** Native `fetch` (injectable `FetchLike`) used throughout, no axios/undici dependency. Ingestion requests correctly include the token and gzip via native `zlib.gzip`. Non-2xx/3xx failures are reported without throwing to `capture()` callers. The `/flags` retry classification remains correct (`isRetryableFlagsFetchError`: network errors except `ECONNREFUSED`, or 502/504 only) and the default retry budget is correct (`featureFlagsRequestMaxRetries` defaults to `1`, giving 2 total attempts). **The backoff timing is still wrong**: fresh read of `retriable()` (`packages/core/src/utils/index.ts:51-78`) confirms it still uses one fixed `props.retryDelay` (default 3000ms) for every retry iteration — no exponential logic exists anywhere in `packages/core`. The `/flags` call site passes no `retryDelay` override, so it inherits the fixed 3000ms default rather than the spec-mandated 300ms→600ms exponential sequence, failing the timing-sensitive acceptance scenarios in `http-client.feature`.
- **Backwards compatibility:** Backward-compatible — changing the fixed 3000ms delay to the spec's exponential 300ms/600ms schedule for the flags-retry path specifically is an internal timing change with no public API impact (aside from tests asserting the old timing).
- **Remediation:** Introduce a dedicated exponential-backoff schedule (300ms base, doubling, capped at the 1-retry default) for the `/flags` retry path in `retriable()`/`isRetryableFlagsFetchError`'s call site, distinct from the general-purpose fixed-delay retry used elsewhere.

### n24 — Local Feature Flag Evaluator (closed 2026-12-21 — now ✅ Pass)

All three gaps this note carried are closed at `8d484afb`: the non-scalar group key now resolves
to no key rather than a host-specific spelling (`isUsableGroupKey` /
`usableGroupKey`, `feature-flags.ts:1656-1666`); the quantified-group regex class is deferred to
remote evaluation (`featureFlagLocalEvaluation.ts:431-435`); and the acceptance-asset sync item is
moot. Three requirements added since are also met — the condition loop checks every filter before
deferring, the filter-type set is closed, and config version 1 dates are read in the project's
timezone. Evidence in the [2026-12-21 re-audit](#2026-12-21-re-audit). Retained for history; the
row carries no note.

### n25 — Retry Queue (🟡 Partial)
- **Spec requires:** `both`. In-memory queue with backpressure/drop-when-full; classify retryable (network errors, 5xx, 429, timeouts) vs. non-retryable (most 4xx) failures; exponential/linear backoff honoring `Retry-After`; retryable failures keep the same events queued for a later, separate flush attempt; success removal by identity/stable-id (not index); terminal/exhausted failures drop the batch.
- **SDK currently:** Retryable classification (v0): network errors, 408/429, or 5xx; non-retryable 4xx correctly drops with an emitted/rethrown error. Overflow handling is oldest-dropped FIFO eviction with a warning log. Post-flush removal is identity-based (matched by UUID first, falling back to object-reference identity), correctly satisfying the anti-regression requirement about concurrently-captured events not being mistaken for the just-sent batch. `Retry-After` is honored, but **only in v1** (`capture-v1/sender.ts:130,165,300-326`) — v0 (still the default pipeline) never reads `Retry-After` anywhere, confirmed unchanged by fresh grep. v0 uses fixed-delay (not exponential) retry — spec-permitted ("exponential *or linear*"), so not a violation, just the weaker of the two policies; v1 does true exponential backoff. The same v1-events-can-be-lost-on-exhausted-retry issue documented under Flush (n9) applies here too — directly contradicting "retryable failures keep the same events queued for a later attempt" for the v1 pipeline specifically, though currently latent since v1 is opt-in-only.
- **Backwards compatibility:** Backward-compatible to add `Retry-After` support to v0 (additive). The v1 queue-loss issue needs the same careful, non-silent fix described under n9.
- **Remediation:** Add `Retry-After` honoring to the v0 retry path in `packages/core/src/utils/index.ts`'s `retriable()`; fix the v1 event-loss issue per n9's remediation.

**New gap 2026-11-02 — the ingestion retry path is neither exponential nor jittered.** sdk-specs
[#132](https://github.com/PostHog/sdk-specs/pull/132) added "Ingestion retry backoff is jittered"
(SHOULD-tier). The monorepo **has** a correct jitter implementation — `packages/core/src/utils/backoff.ts`
exposes `backoffDelayMs(baseMs, failures, jitter, maxMs)` and `drawJitter()`, with the `Retry-After`
floor applied after jitter — but `grep -rn "backoffDelayMs|drawJitter" packages/core/src` shows it is
used **only** by `logs/index.ts` and `traces/index.ts`. The analytics-events ingestion queue still goes
through `retriable()` (`packages/core/src/utils/index.ts:88-109`), which waits a **fixed**
`props.retryDelay` — 3,000 ms by default (`posthog-core-stateless.ts:448`) — on every attempt: no
exponential progression, no jitter, and no `Retry-After` handling at all. Backward-compatible: routing
the ingestion retry through the `backoff.ts` helper the same module already ships is additive and
strictly reduces synchronized retry bursts. This defect is shared with posthog-react-native and
posthog-browser through `@posthog/core`.


**Re-verified 2026-11-23 at `ffdb355c` — [#231](https://github.com/PostHog/sdk-specs/pull/231) refines a
requirement that is still entirely absent.** That change bounds probe coordination to one SDK instance in
one process, bounds each waiting evaluation by one finite deadline, and settles what positive evidence does
to an overlapping probe. posthog-node has nothing to bound: a non-test grep over `packages/node/src` for
`negative`, `missingKey`, `probe` and `knownMissing` still returns no match, so a requested-but-absent key
re-probes `/flags` on every call and concurrent evaluations for the same key each make their own request.
The row stays 🟡 for this one requirement.

### n26 — MCP Analytics (🟡 Partial, new row)
- **Spec requires:** The MCP analytics spec's applicability table lists `@posthog/mcp` under **posthog-js**. In practice `packages/mcp/package.json` declares `posthog-node` as both a workspace dependency and a `^5.0.0` peer dependency — the add-on's host SDK, whose `capture` carries the `$mcp_*` events, is posthog-node, not the browser package. This row is scored here on that basis and cross-referenced from [posthog-js.md](posthog-js.md#n37); **the applicability table and the package's actual host client disagree, and which SDK owns this row is a spec question for a human maintainer**, not something this audit resolves. The requirements themselves: one `$mcp_tool_call` per call reaching a final outcome, always carrying `$mcp_tool_name`, `$mcp_is_error`, `$mcp_duration_ms`, `$mcp_source`, `$session_id` and a request-start `timestamp`; no `$mcp_tool_call` for an `input_required` round, a task handle, or a call naming an unregistered tool (a rule that "applies to every SDK" regardless of capability tags); `$mcp_input_required` and `$mcp_unknown_tool` SHOULD be emitted; events bounded at 102,400 bytes with a normative shrink order; `$lib` of the form `posthog-<runtime>-mcp`.
- **SDK currently:** `packages/mcp` is the richest MCP implementation in this matrix and the one posthog-js's audit already examined in detail at `6538babc`; re-reading it at this run's commit confirmed both gaps are unchanged — `grep -rn 'mcp_unknown_tool\|mcp_input_required' packages/mcp/src` returns **zero** matches, and the suite still asserts the misreporting behavior directly in `packages/mcp/src/__tests__/error-capture.test.ts:162` ("captures errors for unknown tool names") — so rather than restate the rest of the evidence this note defers to [posthog-js.md](posthog-js.md#n37) for it. In summary: the required `$mcp_tool_call` properties, session derivation, injected arguments, server build, feedback tool and size bound are all present; **neither `$mcp_unknown_tool` nor `$mcp_input_required` is emitted**, and an unknown tool is not merely unreported but *misreported* as a failed `$mcp_tool_call` on both instrumentation paths, inflating the server's own tool error rate with names it never registered.
- **Backwards compatibility:** Backward-compatible — adding the two event names and suppressing the misreported `$mcp_tool_call` are additive and corrective; no existing property changes meaning.
- **Remediation:** Emit `$mcp_unknown_tool` with the requested name instead of a failed `$mcp_tool_call` when the server has no such tool, emit `$mcp_input_required` per round, and declare the matching `@mcp_unknown_tool_capable`/`@mcp_input_required_capable` acceptance tags. Separately, raise the ownership question above with the spec owners so this row is tracked against exactly one SDK.

### n27 — Emails (✅ Pass, new row)
- **Spec requires:** Server SDKs only. `emails.send` / `emails.get`; the `secretKey`, `appHost`,
  `emailRequestTimeoutMs` (15 s) and `emailRequestMaxRetries` (2) client options; the two HTTP paths;
  one idempotency key reused across every attempt of a call; and the normative response → error-name
  table.
- **SDK currently:** `packages/node/src/emails/` (`emails.ts` 459 lines, `errors.ts`, `types.ts`) is
  one of the spec's two named reference surfaces, and the details line up. `SEND_PATH` and
  `STATUS_PATH` (`emails.ts:21-22`) are the spec's exact paths; the status read lower-cases the message
  ID before substitution (`:140`). `connect()` (`:151-177`) resolves the app host from `host`/`appHost`
  and refuses a non-Cloud custom host with a distinct error rather than leaking the secret key to a
  proxy — the spec's "Custom host refusal" requirement. Auth is `Authorization: Bearer <secretKey>`
  with an `Idempotency-Key` header on sends (`:115-117`, `:180-182`). `errors.ts:60-88` reproduces the
  error-name table row for row, including both 409 branches, both 422 branches, both 429 branches, and
  the local `invalid_*` → `validation_error` rule (`:69`). The client options resolve through
  `positiveNumberOr(..., DEFAULT_EMAIL_REQUEST_TIMEOUT_MS)` and
  `nonNegativeIntegerOr(..., DEFAULT_EMAIL_REQUEST_MAX_RETRIES)` (`client.ts:727-728`), and a per-send
  `maxRetries` overrides the client default. `shutdown()` awaits the in-flight set (`emails.ts:103-104`),
  satisfying the Shutdown requirement, and a disabled or shut-down client raises `client_disabled` /
  `client_closed` rather than sending.
- **Backwards compatibility:** n/a — Pass.

<a id="n28"></a>

### n28 — Experiment Exposure (🟡 Partial, new row)
- **Spec requires:** `openspec/specs/experiment-exposure/spec.md`. Applicability is "every client or server SDK that reads `/flags?v=4` records", which posthog-node does (`packages/node/src/client.ts:1405`). A tracked read whose record is a complete config version 2 experiment split SHALL also emit one `$experiment_exposure`, deduped in its own namespace on `(groups, flag key, config version, rule ID, variant key)`, carrying `$feature_flag`, `$feature_flag_response`, `$feature_flag_variant_key`, `$feature_flag_rule_id` and `locally_evaluated`, and never `$feature_flag_config_version`, `$feature_flag_reason_code`, `$feature_flag_rule_type`, `$experiment_exposure_source`, an experiment ID or a forced variant. A malformed split fails closed. "Locally evaluated results": a server SDK that evaluates config version 2 flags locally SHALL produce the same reason code, rule ID, rule type and variant key the flags service would, and send the same exposure with `locally_evaluated` true.
- **SDK currently (`ffdb355c`):** posthog-node is the only SDK in this matrix that implements the capability, and the remote path is a close match. `buildConfigVersion2FlagEvents` (`packages/node/src/flag-events.ts:206-283`) builds both events in one step from the parsed record; `ruleAttribution` (`:109-129`) reports the rule only for the reason codes that allow it, requires the hyphenated UUID form (`:74`, `:120`), and returns a rule-less attribution for a split missing its rule ID, rule type or variant key, so a malformed split sends no exposure. The exposure's dedupe key is `[key, groupEntries, 2, ruleId, variantKey]` (`:277`), tracked in `_experimentExposuresReported` separately from `_distinctIdHasSentFlagCalls` (`client.ts:3266-3274`), and both namespaces clear on shutdown (`:3900-3901`). `EXPOSURE_REMOVED` (`flag-events.ts:55-62`) pins out the four forbidden properties plus the experiment ID and forced variant, even when a super or context property carries them, and the variant key is sent as `$feature_flag_variant_key`, the contract 10.0.0 spelling of [#203](https://github.com/PostHog/sdk-specs/pull/203).
- **Gap — a locally evaluated experiment split sends no exposure.** Local evaluation produces no config version 2 attribution: a non-test grep for `variant_key`, `rule_id` and `experiment_split` over `packages/node/src/extensions/feature-flags/feature-flags.ts`, `packages/node/src/types.ts` and `packages/core/src/featureFlagLocalEvaluation.ts` returns nothing, and the local branch of the single-flag read passes no record to `_captureFlagCalledEventIfNeeded` (`client.ts:2398`), so `ruleAttribution` returns `undefined` and the read falls through to the config version 1 path. A project whose experiment flag is evaluated locally therefore gets no `$experiment_exposure` from the SDK at all, where the spec requires one with `locally_evaluated` true. The `locally_evaluated` property itself is already plumbed (`client.ts:2370`, `flag-events.ts:265`), so the remote path reports it correctly.
- **Second gap, shared with [n21](#n21):** an exposure built from a locally evaluated read would also be missing `$feature_flag_version`, which the properties requirement asks for "with the value it puts on the paired `$feature_flag_called` event".
- **Backwards compatibility:** Backward-compatible — carrying the rule ID, rule type, reason code and variant key through local evaluation and emitting the exposure adds events for a case that emits none today, and changes no public surface.
- **Remediation:** Extend the local flag-definition type and the evaluator to carry `config_version`, the matched rule's ID and type, the reason code and the assigned variant key, then build a `ParsedFlagRecord`-shaped result from them so the existing `buildConfigVersion2FlagEvents` path handles local reads unchanged.

<a id="n29"></a>

### n29 — Get Remote Config Payload (🟡 Partial, new row)
- **Spec requires:** `openspec/specs/get-remote-config-payload/spec.md` (new capability, [#220](https://github.com/PostHog/sdk-specs/pull/220)), whose reference surface is posthog-node's `getRemoteConfigPayload(flagKey)`. `GET {host}/api/projects/@current/feature_flags/{flag key}/remote_config?token={project token}` with `Authorization: Bearer {secret key}`; **flag key containment** — the key SHALL NOT change the path outside its one segment, met either by percent-encoding it or by refusing it, and a key of `.` or `..` SHALL be refused; a disabled client or one whose project token is empty or whitespace-only SHALL send nothing; a missing secret key — unset, empty or whitespace-only — SHALL be reported through the error channel or a warning log and SHALL return no result; decode the body as JSON and parse a decoded string once more; one request per call, no caching, no events.
- **SDK currently (`ffdb355c`):** the route, auth header, double decode, one-request-per-call, no-cache and no-event rules are all met. `_requestRemoteConfigPayload` (`packages/node/src/client.ts:3908-3943`) builds the exact path, sends the secret key in `Authorization` only and the project token in the query, makes one `fetch` with no retry, and emits transport failures on the error emitter rather than throwing. The public method (`:2659-2688`) decodes once and re-parses a decoded string, falling back to the string when the second parse fails.
- **Gap 1 — the flag key is interpolated raw.** `${this.host}/api/projects/@current/feature_flags/${flagKey}/remote_config?token=…` (`:3914`) applies no encoding and no refusal, so `a/b` adds a path segment, `a?b` adds a query, `a#b` adds a fragment, and `../../../users/@me/` resolves off the route entirely — the containment requirement's worked examples. `encodeURIComponent(this.apiKey)` on the token shows the encoding helper is already at hand one line over.
- **Gap 2 — blank credentials are not treated as missing.** The gate is `if (this.disabled || !this.apiKey || !this.options.personalApiKey)` (`:3909-3911`), which catches empty strings but not whitespace-only ones, so a client created with the project token `"  "` sends a request and a whitespace-only secret key is sent as `Bearer    `.
- **Gap 3 — a missing secret key throws to the caller.** `getRemoteConfigPayload` raises `new Error('Personal API key is required for remote config payload decryption')` (`:2666`), rejecting the returned promise, where the requirement asks for the SDK's error channel or a warning log plus no result. posthog-java logs a warning and returns `null`, which is the shape to copy.
- **Not a gap:** a non-2xx body is returned as the payload rather than treated as a failure — the spec's "Failure status" is a SHOULD and says "an SDK that returns the body still conforms" — and an empty 2xx body rejects, which "Empty body" also allows.
- **Backwards compatibility:** Backward-compatible for gaps 1 and 2 — encoding a key that today produces a malformed request, and refusing a blank credential that today produces an unauthorized one, change no call that works. Gap 3 is **Needs deprecation path**: callers may be catching the thrown error today, so the warning-plus-`undefined` shape should ship alongside a deprecation note for one minor release.
- **Remediation:** Percent-encode the flag key with `encodeURIComponent` and refuse `.`, `..` and a blank key before the request; trim-check the project token and the secret key in the gate; and replace the throw with a logged warning returning `undefined`.

<a id="n30"></a>

### n30 — Setup (🟡 Partial, new score on changed applicability)
- **Spec requires:** [#245](https://github.com/PostHog/sdk-specs/pull/245) changed `setup`'s applicability from `client` to `both`, so two of its requirements now reach a server SDK. **Super properties at setup:** every SDK, client and server, SHALL accept an optional `superProperties` map on its initialization surface (that exact name in Node), and a server SDK that also exposes runtime `register()`/`unregister()` — the spec names posthog-node explicitly — SHALL seed that registry at initialization so runtime mutations interact with configured super properties consistently. On capture v1 it SHALL also accept global default options under `superOptions`. Per-event caller properties SHALL win over configured super properties. **Project token environment variable name:** where an SDK reads the token from the environment the variable SHALL be `POSTHOG_PROJECT_TOKEN`; an SDK that reads the token only from code is conformant.
- **SDK currently:** The environment-variable requirement is satisfied by not applying — `PostHogOptions` takes the token as the constructor's first argument and nothing in `packages/node/src` reads `POSTHOG_PROJECT_TOKEN` or `POSTHOG_API_KEY` (zero matches outside tests). **The super-properties requirement is unmet:** `superProperties` appears nowhere in `packages/node/src` or `packages/core/src`, and neither does an alias under another name. The store the spec says to seed does exist and works — `register()`/`unregister()` on `PostHogCoreStateless` merge into `this.props`, and `_prepareEventMessage` merges `this.props` into every outgoing event with per-call properties winning — so the gap is purely that there is no way to populate it at construction. `registerOptions()` likewise exists at runtime with no `superOptions` init-time form. A caller wanting launch-time metadata on the first event has to call `register()` after the constructor, which is a different ordering from the one the spec fixes.
- **Backwards compatibility:** Backward-compatible — adding an optional `superProperties` (and `superOptions`) member to `PostHogOptions` and seeding the existing registry from it is purely additive, with the absent/`null`/empty case specified to have no side effect at all.
- **Remediation:** Add `superProperties?: PostHogEventProperties` and `superOptions?: EventOptions` to `PostHogOptions`, and in the constructor seed them through the same code path `register()`/`registerOptions()` use, before any capture can run, so precedence and reserved-key handling stay identical by construction. Node has no persistence and is not required to expose `reset()`, so the client-only persistence and reset clauses do not apply.
