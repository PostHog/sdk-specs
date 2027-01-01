# posthog-ruby — SDK Compliance

**Repo:** [PostHog/posthog-ruby](https://github.com/PostHog/posthog-ruby)
**Audited commit:** `24d9cb3` ([commit](https://github.com/PostHog/posthog-ruby/commit/24d9cb3)), posthog-ruby 3.51.3 — **re-audited on 2026-12-28**, targeted scope, see [2026-12-28 re-audit](#2026-12-28-re-audit). Earlier pointers: `bba243b2` (2026-11-30, 3.36.0), `c08fd1b9` (2026-11-09)
**Audited against sdk-specs commit:** `13a2afb` (the rows the 2026-12-28 scope names); `6c979c7` for the rest
**Summary:** 12 ✅ · 16 🟡 · 6 ❌ · 42 ➖ · 0 ❓ (76 rows; 2026-11-30 at `bba243b2` scored 11/15/7/38/0 on 71 rows)

**2026-12-01 spec change, still open at 3.51.3:** `capture` now has **Events omit the properties PostHog does not store** (change `stop-sending-dropped-event-properties`), whose note says when SDK releases ship. This SDK still adds `$active_feature_flags` (`lib/posthog/field_parser.rb:169`, `lib/posthog/feature_flag_evaluations.rb:169` at `24d9cb3`) and `$feature_flag_payload` on `$feature_flag_called` (`lib/posthog/feature_flag_evaluations.rb:203`). Re-checked this run; unchanged.

<a id="2026-12-28-re-audit"></a>
**Scope of the 2026-12-28 run — a targeted re-audit.** posthog-ruby was selected on rule 1 (a spec
change names it: [#331](https://github.com/PostHog/sdk-specs/pull/331) wrote this SDK's exit flush
into `flush`'s natural-exit list) and rule 2 (the repo moved fifteen minor releases, 3.36.0 →
3.51.3, since the last pointer). This run scored the **five rows new to the matrix** — App Actions,
Identity Resolution, Flag Rules V2 Local Evaluation, Session Replay Network Timing and Workload
Identity — and re-scored every row the sdk-specs delta since `6c979c7` lands on: Flush
([#331](https://github.com/PostHog/sdk-specs/pull/331), [#309](https://github.com/PostHog/sdk-specs/pull/309)),
Setup ([#245](https://github.com/PostHog/sdk-specs/pull/245)), Flag Definition Loader
([#305](https://github.com/PostHog/sdk-specs/pull/305), [#323](https://github.com/PostHog/sdk-specs/pull/323),
[#314](https://github.com/PostHog/sdk-specs/pull/314)), Local Feature Flag Evaluator
([#305](https://github.com/PostHog/sdk-specs/pull/305), [#289](https://github.com/PostHog/sdk-specs/pull/289),
[#234](https://github.com/PostHog/sdk-specs/pull/234)), Feature Flag Called Tracker
([#281](https://github.com/PostHog/sdk-specs/pull/281)), MCP Analytics (five `mcp-analytics`
changes), and the four payload rows the release notes point at. Rows outside that set carry forward
from 2026-11-30 and say so.

**Headline: the biggest single-run improvement of any server SDK in this matrix so far — four rows
up, two down, and both of the down moves are new spec text rather than regressions.** 3.37–3.51
closed every open item on [n15] (holdouts, dependency-in-own-context, known-absent property keys,
per-condition group aggregation) and the `parse_payload` defect that three rows shared. The two
downgrades are **Setup** (the new `super_properties` requirement, which this SDK does not have) and
**Flag Definition Loader** (the new project-timezone requirement, which it does not retain).

**Scope of the 2026-11-30 run — a targeted re-audit.** The repo advanced from `c08fd1b9` to
`bba243b2` (3.34.x → 3.36.0) and sdk-specs advanced to `6c979c7`. This run derived the **two rows new
to the matrix** (Get Remote Config Payload, Session Replay Trigger Groups) and re-scored every row
this cycle's spec delta lands on: MCP Analytics (four `mcp-analytics` changes), Local Feature Flag
Evaluator (four `local-feature-flag-evaluator` changes), Is Feature Enabled and Evaluate Flags. Rows
outside that set carry forward from 2026-11-09 and say so.

**Headline: posthog-ruby is now the reference implementation of the MCP client conversation id
table.** 3.36.0 shipped all six rows of it — including the three
[#261](https://github.com/PostHog/sdk-specs/pull/261) added four days ago — byte-for-byte against the
spec's recognition rules, plus `$mcp_session_source` on every event. No other SDK in this matrix has
the full table. See [n21].

Note on repo layout: `posthog-ruby` is a monorepo containing the core gem plus a Rails
integration gem. Core SDK logic lives at `lib/posthog/`: `client.rb` — the main public API
surface (`capture`, `identify`, `group_identify`, `alias`, `capture_exception`, the deprecated
single-flag getters, `evaluate_flags`/`FeatureFlagEvaluations`, `flush`, `shutdown`);
`feature_flags.rb` — `FeatureFlagsPoller`, the local-evaluation engine, ETag-based definition
polling, and flag/cohort/semver matching; `feature_flag_evaluations.rb` — the snapshot class;
`feature_flag_result.rb` — the structured single-flag result and the shared `parse_payload`
helper; `flag_definition_cache.rb` — the `FlagDefinitionCacheProvider` interface for distributed
definition caching; `field_parser.rb` — wire-format event hashes; `message_batch.rb`/
`send_worker.rb`/`noop_worker.rb` — batching and the background worker; `transport.rb`/
`backoff_policy.rb` — HTTP transport and retry/backoff; `exception_capture.rb` — `$exception_list`
and stacktrace building; `internal/context.rb` — per-thread request context.

**New since the last audit:** a substantial `lib/posthog/mcp/` subtree (~4,000 lines: MCP server
instrumentation, sanitization, truncation, session/identity tracking, a Rack middleware). It is
`PostHog::MCP`, this SDK's implementation of the MCP Analytics contract
(`openspec/specs/mcp-analytics/spec.md`). This audit predates the spec naming it, so the matrix below
has no MCP Analytics row yet and the greps cited in the notes exclude `mcp/`. The next audit adds
that row.

**Re-audit note (this run):** This is a re-audit. The SDK was last audited 2026-08-06 at
`31c187f` against sdk-specs `6369cae`; the repo has since advanced to `185060a`, but outside the
new `mcp/` subtree the core changed very little — a `headers` transport option, `send_batch`
accepting any 2xx rather than exactly 200, a nil-body guard in `Transport`, and two rubocop
comment renames. Selection this run was driven by rule 1 (affected by spec changes): the
sdk-specs delta is dominated by server-side flag semantics — `local-feature-flag-evaluator`
(+929 lines), `evaluate-flags` (+209), the three `get-feature-flag-*` payload contracts, and
`flag-definition-loader` (+73) — plus a `flush`/`shutdown` amendment (PR #35) written specifically
around this SDK's signature. Four contracts were audited here for the first time (Capture AI,
Evaluate Flags, Exception Event Metadata, Session Replay Debug Properties), taking the matrix
from 59 to 63 rows. **One row improved on a code change:** Before Send Hook now drops the event
when a hook raises, which is what the amended spec requires (the previous audit recorded the
older fall-back-to-original behavior). **Four rows were downgraded on new spec requirements**
rather than regressions — the three payload contracts and Local Feature Flag Evaluator — and
three of those four trace to a single helper, `FeatureFlagResult.parse_payload`, returning the
raw string when `JSON.parse` fails.

| # | Contract | Status | Note |
|---|----------|--------|------|
| 1 | Alias | 🟡 | [n1] |
| 2 | Application Lifecycle | ➖ | mobile/native app install/foreground/background lifecycle; spec excludes server SDKs explicitly, acceptance is `@client`-only |
| 3 | Autocapture | ➖ | browser/mobile UI-event auto-capture; spec excludes server SDKs explicitly (no UI event stream), acceptance is `@client`-only |
| 4 | Before Send Hook | 🟡 | [n2] |
| 5 | Bootstrap | ➖ | client-side cold-start flag/identity hydration from server-rendered values (`Applicability: client`); acceptance is `@client`-only; no local-storage/cold-start problem exists server-side |
| 6 | Capture | 🟡 | [n3] |
| 7 | Capture AI | ➖ | `Applicability: server`, but the spec names this SDK directly in its own scope note: "Other server SDKs (Rust, Go, Ruby, ...) adopt this spec if and when they add AI support; until then their AI events ride plain `capture` under its standard limits" (`openspec/specs/capture-ai/spec.md:19-25`). posthog-ruby ships no AI surface — `grep -rn 'capture_ai\|ai_generation' lib/ --include=*.rb` (excluding the unrelated `lib/posthog/mcp/` instrumentation) returns zero matches — so there is no isolated AI route to judge |
| 8 | Capture Exception | ✅ |  |
| 9 | Consent Gating | ➖ | client-side persistent per-user consent gate (`Applicability: client`); acceptance is `@client`-only; Ruby's constructor-time `@disabled` (missing API key) is a distinct, coarser mechanism |
| 10 | Create Person Profile | ➖ | client-side identity/profile-control API (`Applicability: client`); no server acceptance scenario |
| 11 | Debug | ➖ | spec's own carve-out: "some SDKs expose only configuration-time logging options instead of a public runtime method" — Ruby's `debug(msg)` (`logging.rb:17`) is an ordinary log-line emitter, not a runtime enable/disable toggle; acceptance is `@client`-only |
| 12 | Device ID Generator | ➖ | client-side persisted anonymous/device-id bootstrap (`Applicability: client`); acceptance is `@client`-only; Ruby is stateless per call with no device-id concept |
| 13 | Evaluate Flags | 🟡 | [n5] |
| 14 | Event Batcher | ✅ |  |
| 15 | Exception Event Metadata | ❌ | [n6] |
| 16 | Exception Steps | ➖ | spec explicitly scopes single-user breadcrumb buffer to client SDKs; server/multi-tenant explicitly out of scope pending a follow-up spec; acceptance is `@client`-only |
| 17 | Feature Flag Cache | ➖ | spec's own applicability is `client`; unlike the property-for-flags specs, the acceptance scenarios themselves (persisted ambient cache surviving restarts, cleared on `reset`) describe a stateful ambient per-identity cache with no `distinct_id` argument — not mechanically transferable to Ruby's stateless per-call model |
| 18 | Feature Flag Called Tracker | 🟡 | [n7] |
| 19 | Flag Definition Loader | 🟡 | [n24]; previously ✅ — re-verified against the two requirements added this cycle. "Definition snapshots retain the property matching version": satisfied — the poller keeps one frozen `Concurrent::AtomicReference` snapshot carrying `flags`, `flags_by_key`, `group_type_mapping`, `cohorts`, `minimal_flag_called_events`, and `property_matching_version` together (`lib/posthog/feature_flags.rb:89-93`), atomically replaced on refresh, and `FlagDefinitionCacheProvider` documents and round-trips the same key set (`lib/posthog/flag_definition_cache.rb:17-38`). "Holdout metadata survives definition loading and caching": satisfied at this layer — definitions are stored as whole parsed hashes, so `filters.holdout.id` and `filters.holdout.exclusion_percentage` survive fetch, cache write, and hydration untruncated; the evaluator then ignores them, which is tracked separately under [n15] |
| 20 | Flush | 🟡 | [n8] |
| 21 | Get Anonymous ID | ➖ | client-side ambient-identity getter (`Applicability: client`); acceptance file is `@client`-only |
| 22 | Get Distinct ID | 🟡 | [n9] |
| 23 | Get Feature Flag | ✅ |  |
| 24 | Get Feature Flag Payload | ✅ | fixed in 3.4x — see [n10] |
| 25 | Get Feature Flag Result | ✅ | fixed in 3.4x — see [n11] |
| 26 | Get Feature Flags | ✅ |  |
| 27 | Get Feature Flags And Payloads | ❌ | [n12] |
| 28 | Get Session ID | ➖ | client-side ambient session-id getter; spec explicitly notes server SDKs are stateless per call and generally lack this; acceptance is `@client`-only |
| 29 | Group | ➖ | client-side ambient-context setter distinct from `group_identify` (`Applicability: client`); spec explicitly notes server SDKs expose `group_identify` directly instead; acceptance is `@client`-only |
| 30 | Group Identify | 🟡 | [n13] |
| 31 | HTTP Client | ✅ |  |
| 32 | Identify | ✅ |  |
| 33 | Is Feature Enabled | ✅ | `default_value:` landed on the canonical snapshot accessor — see [n14](#n14--is-feature-enabled-withdrawn-2026-11-30) |
| 34 | Is Opt Out | ➖ | client-side persisted consent-state getter (`Applicability: client`); acceptance file is `@client`-only |
| 35 | Is Session Replay Active | ➖ | client-side session-replay status getter (`Applicability: client`); acceptance file is `@client`-only |
| 36 | Local Feature Flag Evaluator | ✅ | every open item closed in 3.37–3.51 — see [n15] |
| 37 | Logs | 🟡 | [n16] |
| 38 | On Feature Flags | ➖ | client-side callback/event surface tied to ambient flag state (`Applicability: client`); acceptance file is `@client`-only; Ruby's flag APIs are pull-only |
| 39 | Opt In | ➖ | client-side persistent consent toggle (`Applicability: client`); acceptance file is `@client`-only |
| 40 | Persistent Storage | ➖ | client-side persistent state layer (ambient identity/cached SDK state) (`Applicability: client`); acceptance is `@client`-only; Ruby has no local disk persistence |
| 41 | Register | ➖ | client-side persistent super-properties registry (`Applicability: client`); acceptance file is `@client`-only; Ruby is stateless per call |
| 42 | Reload Feature Flags | ➖ | client-side ambient flag-cache refresh primitive (`Applicability: client`); acceptance file is `@client`-only; Ruby's `reload_feature_flags` (`lib/posthog/client.rb:882-892`) calls `@feature_flags_poller.load_feature_flags(true)` to refetch local-evaluation *definitions* (a distinct capability, see Flag Definition Loader), not a per-identity evaluated-flags cache |
| 43 | Remote Config | ➖ | spec's `client` applicability describes a broad subsystem (replay/surveys/error-tracking config bundled with flag preload, listener notification); acceptance is `@client`-only; Ruby's `get_remote_config_payload` is a narrow, unrelated per-flag encrypted-payload fetch that happens to share the name. Re-checked against the HTTP endpoint contract added this cycle (`openspec/specs/remote-config/spec.md`, PR #70) — still no `/config`-style remote-settings fetch to bind those requirements to |
| 44 | Reset | ➖ | client-side ambient-identity/session/super-properties clear (`Applicability: client`); acceptance file is `@client`-only with no `@server`/`@both` scenarios; no `reset()` public method exists on `Client` |
| 45 | Reset Group Properties For Flags | ❌ | [n17] |
| 46 | Reset Person Properties For Flags | ❌ | [n17] |
| 47 | Retry Queue | 🟡 | [n18] |
| 48 | Screen | ➖ | client-side screen-view capture primitive (`Applicability: client`); no `screen()` symbol exists at all, matching the spec's own carve-out |
| 49 | Session Manager | ➖ | client-side ambient session id/rotation/persistence (`Applicability: client`); acceptance is `@client`-only; Ruby's `Internal::Context`/Rails `request_context.rb` only forward a caller-supplied `session_id`, they don't generate/rotate/persist one |
| 50 | Session Replay Debug Properties | ➖ | new capability this cycle; `Applicability: client` — "Server SDKs do not observe a session timeline and attach none of these keys" (`openspec/specs/session-replay-debug-properties/spec.md:19-21`). Ruby owns no replay subsystem and emits neither `$recording_status` nor any `$sdk_debug_*` key |
| 51 | Session Replay Ingestion Controls | ➖ | browser/mobile session-replay sampling/trigger controls (`Applicability: client`); acceptance is `@client`-only |
| 52 | Session Replay Privacy | ➖ | browser/mobile DOM/screenshot masking (`Applicability: client`); acceptance is `@client`-only |
| 53 | Set Group Properties For Flags | ❌ | [n17] |
| 54 | Set Person Properties | ➖ | client-side ambient-identity property setter (`Applicability: client`); spec's own scope note says server SDKs express this via identify-style event APIs instead; acceptance is `@client`-only |
| 55 | Set Person Properties For Flags | ❌ | [n17] |
| 56 | Setup | 🟡 | [n19] |
| 57 | Shutdown | ✅ | re-verified against the requirement added this cycle (PR [#35](https://github.com/PostHog/sdk-specs/pull/35), which documented Ruby's own signature into the spec): `Client#shutdown(timeout: nil)` (`lib/posthog/client.rb:926`) takes an optional numeric timeout and returns a Boolean — `true` when everything drained, `false` when the deadline elapsed — and resolves rather than raising on timeout, exactly as the amended spec describes |
| 58 | Start Session Recording | ➖ | client-side session-replay control (`Applicability: client`); acceptance file is `@client`-only |
| 59 | Stop Session Recording | ➖ | client-side session-replay control (`Applicability: client`); acceptance file is `@client`-only |
| 60 | Surveys | ➖ | browser/mobile survey display lifecycle (`Applicability: client`); acceptance is `@client`-only |
| 61 | Traces | ➖ | no `startSpan`/`withSpan`/OTLP `/i/v1/traces` implementation anywhere in posthog-ruby or posthog-rails; posthog-rails' OTel usage is scoped to correlating **Logs** with an ambient externally-created span, not to creating/exporting spans itself. Re-checked after this cycle's large `traces` spec rewrite (PRs #56, #58, #61, #68) — still no span surface to measure against |
| 62 | Tracing Headers | 🟡 | [n20] |
| 63 | Unregister | ➖ | client-side persistent super-properties registry (`Applicability: client`); acceptance file is `@client`-only; Ruby is stateless per call |
| 64 | MCP Analytics | 🟡 | [n21] |
| 65 | Emails | ✅ | [n22] |
| 66 | AI Datasets | ➖ | conditional applicability — "Server SDKs **that implement** AI dataset management", reference surface posthog-python only; `grep -rniE 'dataset|scorer' lib/` returns zero matches |
| 67 | AI Scorers | ➖ | conditional applicability — "Server SDKs implementing AI scorer management"; no scorer surface in `lib/` |
| 68 | Offline Evaluations | ➖ | conditional applicability — "Server SDKs implementing offline evaluation uploads"; no experiment/upload surface in `lib/`. This capability also defines the shared app-API client the two rows above depend on, so all three would land together |
| 69 | Experiment Exposure | ➖ | new capability this cycle ([#162](https://github.com/PostHog/sdk-specs/pull/162)). `Applicability` is `both` but conditioned on reading `/flags?v=4` records: "An SDK that does not read them sees config version 2 flags as legacy values and sends no direct exposure." posthog-ruby requests `/flags/?v=2` (`lib/posthog/feature_flags.rb:1857`) and has no config-version-2 surface anywhere — `grep -rnE 'config_version\|experiment_split\|experiment_exposure\|rule_id\|variant_key' lib/` returns zero matches. Abstaining is what the applicability sentence sanctions, so there is no deviation to score; see the same row on posthog-php and posthog-go, and the scope question raised in `compliance/README.md` |
| 70 | Get Remote Config Payload | 🟡 | [n23] |
| 71 | Session Replay Trigger Groups | ➖ | new capability this cycle ([#241](https://github.com/PostHog/sdk-specs/pull/241)). `Applicability: client` — "browser and UI/mobile SDKs that own session replay capture. Server SDKs are out of scope" (`openspec/specs/session-replay-trigger-groups/spec.md:11`). Ruby owns no replay subsystem and reads no `sessionRecording` config |
| 72 | App Actions | ➖ | `client` applicability, mobile platforms with App Intents (iOS) or App Functions (Android): "Flutter and React Native add no wrapper of their own" (`openspec/specs/app-actions/spec.md:19-22`). posthog-ruby is a server SDK with no mobile surface and no capture wrapper for a system-run action |
| 73 | Identity Resolution | ➖ | `backend` applicability: the spec states that "every SDK relies on this contract, and no SDK implements it", and that its scenarios are checked against ingestion rather than through the SDK harness |
| 74 | Flag Rules V2 Local Evaluation | 🟡 | [n25] |
| 75 | Session Replay Network Timing | ➖ | `client` applicability, mobile SDKs that own session replay capture and hook an HTTP client; "Browser SDKs are out of scope… Server SDKs are out of scope" (`openspec/specs/session-replay-network-timing/spec.md:30-31`). posthog-ruby owns no replay subsystem and emits no `$snapshot` |
| 76 | Workload Identity | ➖ | conditional applicability: a server SDK that loads local-evaluation definitions **MAY** offer workload identity (`openspec/specs/workload-identity/spec.md:26`), and posthog-ruby offers none — `grep -rn 'workload' lib/` returns zero matches, and local evaluation is gated on `secret_key` — so the contract does not bite. The same reading this file applies to AI Datasets, AI Scorers and Offline Evaluations, and that [posthog-java.md](posthog-java.md) applies to the same row. Re-scope to ❌ if the spec is ever widened to require it |

## Notes

### n1 — Alias (🟡 Partial)
- **Spec requires:** `both` applicability. Server-side flow: "Validate inputs. Both the existing id and the alias target id must be present." The `@both`-tagged acceptance scenario "Alias is dropped when required identities are missing" expects: no event enqueued, and "the SDK should record a validation warning" — i.e. drop + warn, not raise. (The spec's own Error-handling section does note "some [server SDKs] raise validation errors (for example Ruby and Go validators)" as an acknowledged variation, but the concrete acceptance scenario's THEN clause still specifies drop-and-warn semantics, not an uncaught exception propagating to caller code.)
- **SDK currently:** `Client#alias` (`lib/posthog/client.rb:447-453`) delegates to `FieldParser.parse_for_alias` (`lib/posthog/field_parser.rb:105-124`), which calls `check_presence!(alias_field, 'alias')` (`field_parser.rb:111`) and, via `parse_common_fields`, `check_presence!(distinct_id, 'distinct_id')`. `check_presence!` (`field_parser.rb:182-186`) unconditionally `raise ArgumentError` on nil/empty. This is confirmed as intentional, tested behavior: `spec/posthog/client_spec.rb:1522` (`expect { client.alias distinct_id: 1234 }.to raise_error(ArgumentError)`) and `:1526` (missing `alias`) both hard-assert the raise. A raised `ArgumentError` propagating to caller code in a Rails controller/Sidekiq job is a crash, not the spec's "drop silently + log a validation warning."
- **Backwards compatibility:** Breaking — the SDK's own test suite hard-asserts the raise; flipping to drop+warn changes an observable, documented, tested behavior for any caller currently relying on (or incidentally catching) the exception.
- **Remediation:** Change `check_presence!`-driven validation failures in `alias` (and the shared `parse_common_fields` distinct_id check) to log a warning and return a sentinel (no event enqueued) instead of raising, ideally behind a deprecation window (warn-then-raise for one minor, then drop-silently by default) given the existing tested contract.


### n2 — Before Send Hook (🟡 Partial)
- **Spec requires:** `both` applicability, acceptance `@both`. A `beforeSend(event) -> event | null` hook run before enqueue; mutate or drop (`null`/`nil` return); spec notes some SDKs support hook chaining via an array of hooks, run in order, stopping the chain on a drop. **Changed this cycle** (PR [#43](https://github.com/PostHog/sdk-specs/pull/43), a breaking spec change): "If any before-send hook throws, the SDK SHALL catch the exception, record a warning, stop the remaining hook chain, and **drop the event**. The SDK MUST NOT enqueue the original event or the last successfully transformed value."
- **SDK currently:** `@before_send = opts[:before_send]` (`lib/posthog/client.rb:225`), invoked from `process_before_send` (`client.rb:1122-1141`), called from `enqueue` (`client.rb:1150`). Correctly mutates/drops on `nil` return (`client.rb:1129-1133`) and, on a raised exception inside the hook, catches it, logs `"Error in beforeSend function - dropping event"`, and returns `nil` so `enqueue` drops the event (`lib/posthog/client.rb:1136-1139`, with `return false if action.nil? || action.empty?` at `client.rb:1152`) — **this satisfies the new drop-on-throw requirement**, and is a change since the previous audit, which recorded the older fall-back-to-original behavior. All 3 published acceptance scenarios pass. Gap: `@before_send` is treated as a single callable only — `process_before_send` calls `@before_send.call(action)` directly with no branch for an `Array` of hooks; passing an array of procs would raise `NoMethodError` (`Array#call`), which is caught by the same `rescue StandardError` and silently masked as a fallback to the original event rather than the spec's intended sequential chain-with-early-stop-on-drop semantics.
- **Backwards compatibility:** Backward-compatible — branching on `@before_send.is_a?(Array)` in `process_before_send` and reducing over the hooks (stopping on a `nil`/drop) is purely additive; existing single-callable configuration is unaffected.
- **Remediation:** Add array-of-hooks support to `process_before_send`: iterate in order, feed each hook's output into the next, stop and drop on any hook returning `nil`.


### n3 — Capture (🟡 Partial)
- **Spec requires:** `both` applicability. Error handling: "**Drop silently** on: disabled SDK, opted-out user, empty/invalid event name, invalid distinct id (server)... **Never throw** to the caller under normal operation. Capture is latency-sensitive and lives on the hot path of application code; SDKs are expected to absorb all I/O and serialization errors internally." Also implies a dynamic opt-out mechanism the `@both`-tagged capture acceptance scenarios can exercise.
- **SDK currently:** Two distinct gaps. (1) `Client#capture` (`client.rb:291-371`) delegates to `FieldParser.parse_for_capture` (`field_parser.rb:24-47`), which calls `check_presence!(event, 'event')` (`field_parser.rb:30`) — `client.capture(distinct_id: 'user')` (no `event`) raises `ArgumentError`, confirmed by the SDK's own test at `spec/posthog/client_spec.rb:325-329` (`expect { client.capture(distinct_id: 'user') }.to raise_error(ArgumentError)`), directly contradicting the spec's "drop silently on empty/invalid event name... never throw." (2) There is no dynamic, runtime-toggleable opt-out API anywhere: `grep` for `opt_out`/`opt_in`/`is_opted_out` across `lib/posthog/*.rb` returns zero matches. The only short-circuit is the constructor-time `@disabled` flag (`client.rb:142`, checked at `client.rb:292`), a static kill-switch set once when the API key is missing/blank — not a dynamic per-call opt-out toggle a caller can flip at runtime.
- **Backwards compatibility:** Breaking for (1) — the SDK's own test suite hard-asserts the raise, so silencing it changes tested behavior; should ship as a deprecation-then-change. Backward-compatible for (2) — adding new `opt_out_capturing()`/`opt_in_capturing()`/`is_opted_out?()` methods is purely additive.
- **Remediation:** Change the missing/empty `event` validation path to log-and-drop (return `false`) instead of raising, on a deprecation timeline given existing test coverage. Separately, add a dynamic opt-out API distinct from the static `@disabled` kill switch.
- **Two new `capture` requirements this cycle:** (1) "Capture drops null-valued object properties" (`openspec/specs/capture/spec.md:230`) requires recursively omitting object members whose value is an explicit null before wire and disk serialization, while leaving null *array elements* at their indices. Ruby does no such cleanup — `grep -rn 'compact' lib/posthog/field_parser.rb lib/posthog/message_batch.rb lib/posthog/client.rb` returns nothing, and `FieldParser` (`lib/posthog/field_parser.rb:130-160`) hands the properties hash straight through to `MessageBatch`/`JSON.generate`, so `{ test: nil }` goes out as `{"test":null}`. (2) UTC timestamp normalization is **satisfied** — `FieldParser` stamps `timestamp: time_in_iso8601(timestamp.getutc)` (`lib/posthog/field_parser.rb:153`), coercing any caller-supplied zone to UTC. One narrow deviation inside that second requirement: the spec asks for sub-second precision to be preserved "when the input carries it", but `Utils.time_in_iso8601` hardcodes `fraction_digits = 3` (`lib/posthog/utils.rb:74`), so a microsecond-precision `Time` is truncated to milliseconds.
- **Backwards compatibility (null-property drop):** Backward-compatible — a serializer-side recursive filter only removes members that are already semantically absent, and the public API keeps accepting nils.
- **Remediation (null-property drop):** Add a recursive `strip_null_object_members` in `FieldParser`, applied after `before_send`, that deletes nil-valued hash members (descending into nested hashes and into hashes nested inside arrays) while leaving array elements positionally intact; separately, let `time_in_iso8601` pass through the input's own sub-second precision.

### n5 — Evaluate Flags (🟡 Partial)
- **Spec requires:** `openspec/specs/evaluate-flags/spec.md`. Under "Evaluation identity, inputs, and data sources" (spec line 46) a server SDK with a local-definition refresh lifecycle SHALL retain finite-capacity negative knowledge for a requested key absent from both the loaded definitions and a clean remote fallback, clear it after every successful definitions refresh, and coordinate concurrent evaluations onto one in-flight existence probe for the same unknown key. Under "Snapshot payload access" (spec line 226) a malformed serialized payload SHALL be logged and returned as the no-payload sentinel, "never the malformed raw string".
- **SDK currently:** the snapshot API itself is in good shape. `Client#evaluate_flags` (`lib/posthog/client.rb:643-773`) distinguishes a nil `flag_keys` from an explicitly empty one (`return FeatureFlagEvaluations.new(...flags: {}...) if flag_keys && flag_keys.empty?`, `client.rb:660-664`), skips the `/flags` round trip when every requested key resolved locally (`all_requested_flags_resolved_locally`, `client.rb:722`), makes at most one remote request, and never lets a remote record overwrite a local one (`next if locally_evaluated_keys.include?(key_str)`, `client.rb:741`). `FeatureFlagEvaluations` (`lib/posthog/feature_flag_evaluations.rb`) implements lazy access tracking in `_record_access`, silent `get_flag_payload`, and no-I/O `only`/`only_accessed` filters. Two gaps: (1) **no negative-knowledge retention or probe coordination exists** — `grep -rn 'omission\|negative_knowledge\|missing_key' lib/` returns nothing, so a requested-but-deleted key re-probes `/flags` on every single call forever, with no definitions-generation bookkeeping and no coalescing of concurrent probes. (2) the snapshot's payloads are built by `FeatureFlagResult.parse_payload` (`client.rb:696` local, `client.rb:750` remote), which **returns the raw serialized string** when `JSON.parse` raises (`lib/posthog/feature_flag_result.rb:74-78`) — the exact outcome the spec forbids; see [n10], which tracks the same defect from the payload-getter contract's angle.
- **Backwards compatibility:** Backward-compatible for the negative-knowledge work (new private state, no signature change). **Needs deprecation path** for the payload fix: callers who today receive a raw malformed string and rescue on it would start receiving `nil`, so the change should ship with a release note even though the current behavior is the defect.
- **Remediation:** Add a bounded per-poller missing-key set stamped with the flag-definition generation, consulted before deciding to call `get_flags`, cleared on every successful `load_feature_flags` (including the not-modified and shared-cache-hydration paths), and never populated from a quota-limited or `errorsWhileComputingFlags` response. Separately, fix `FeatureFlagResult.parse_payload` to log through the SDK logger and return `nil` on `JSON::ParserError` instead of the raw string (see [n10]).


**Re-scored 2026-12-28 at `24d9cb3`. Still 🟡; one of the two gaps is closed.**

- **Malformed snapshot payloads — fixed.** `FeatureFlagResult.parse_payload`
  (`lib/posthog/feature_flag_result.rb`) now logs through the SDK logger
  (`"[FEATURE FLAGS] Discarding a payload that is not valid JSON"`) and returns `nil` on
  `JSON::ParserError` instead of the raw string, which is what the spec's "never the malformed raw
  string" demands. The snapshot's payload field is built through that helper (`client.rb:804-805`
  local, `client.rb:862` remote), so this closes the half of the requirement [n10] shared.
- **Negative knowledge and probe coordination — still absent.** `grep -rnE 'missing_key|negative|unknown_key|absent_key' lib/posthog/*.rb`
  still returns nothing relevant, so a requested-but-deleted key re-probes `/flags` on every call,
  with no definitions-generation bookkeeping and no coalescing of concurrent probes. Remediation is
  unchanged.

### n6 — Exception Event Metadata (❌ Fail)
- **Spec requires:** `openspec/specs/exception-event-metadata/spec.md`. Nested entries SHALL carry `mechanism.type = "chained"`, `mechanism.source`, `parent_id`, and a unique `exception_id`; each nested entry SHALL preserve *its own* independently known handled state and the producer "MUST NOT copy, invert, or otherwise derive the value solely from the outermost entry" — when unknown it SHALL omit `mechanism.handled`. `mechanism.synthetic` SHALL be set per-entry when provenance is known. `$exception_level` SHALL be derived from the boundary default table and serialized as one of `fatal`/`error`/`warning`/`log`/`info`/`debug`. `$exception_source` SHALL name the concrete integration (`rails.middleware`, `rails.error_reporter`, `rails.active_job` for this platform). And: "Application property bags MUST NOT override SDK-owned `$exception_list`, `$exception_level`, `$exception_source`, `$debug_images`, or processor-owned properties."
- **SDK currently:** Ruby is the furthest along of the server SDKs audited this cycle on the linkage half of this contract, and fails the ownership and per-entry halves. Implemented correctly: `ExceptionCapture.chain_mechanism` (`lib/posthog/exception_capture.rb:60-69`) assigns a sequential `exception_id` to every entry and sets `'type' => 'chained'`, `'source' => 'cause'`, and `'parent_id' => exception_id - 1` on every non-outermost entry; `build_exception_list` (`exception_capture.rb:38-55`) walks `cause` outermost-first, caps the chain at `MAX_CHAINED_EXCEPTIONS = 50` (`exception_capture.rb:26`), and guards against cause cycles with an identity-compared `seen` set. Four defects: (1) `chain_mechanism` starts from `root_mechanism.merge(...)`, so every nested entry **inherits the outermost's `handled`** — with the module default `DEFAULT_MECHANISM = { 'type' => 'generic', 'handled' => true }` (`exception_capture.rb:28`) a cause is always stamped `handled: true`, and an integration passing `mechanism: { 'handled' => false }` stamps every cause `handled: false`; the spec requires omission in both cases. (2) `mechanism.synthetic` is never emitted anywhere — `grep -rn 'synthetic' lib/` returns nothing — including for the string-input path (`coerce_exception_input`, `exception_capture.rb:230`), which converts a non-exception into an exception representation and is exactly the case the spec's table marks `synthetic: true`. (3) `$exception_level` is never emitted — `grep -rn 'exception_level' lib/` returns nothing — so no capture boundary carries the `error`/`fatal` default the spec's table mandates. (4) `Client#capture_exception` (`lib/posthog/client.rb:410-429`) builds `properties = { '$exception_list' => exception_list }` and then runs `properties.merge!(additional_properties)` (`client.rb:418`), so a caller passing `additional_properties` containing `'$exception_list'` (or `'$exception_level'`, or `'$exception_source'`) silently overwrites the SDK-owned value — the precedence rule is inverted relative to the spec's MUST NOT. `$exception_source` itself is never set by the core gem on any path.
- **2026-11-09 re-verification — the trace-context requirement added this cycle is satisfied; the four defects above are unchanged.** [#123](https://github.com/PostHog/sdk-specs/pull/123) added "Active trace context on exception events" and "Absent or unreadable trace context on exception events". `Client#active_trace_properties` (`lib/posthog/client.rb:1024-1041`) implements both: it looks the API up only when the application already loaded it (`return {} unless defined?(::OpenTelemetry::Trace)`, so OTel stays an optional dependency), requires `context.valid?`, validates `$trace_id` as exactly 32 lowercase hex and `$span_id` as exactly 16 and rejects the all-zero forms, keeps leading zeros, ignores the sampling flag so an unsampled span still sets the IDs, defers to a caller/request-context value for either key rather than overwriting it, and rescues `StandardError, LoadError` to `{}` so a failed read never drops the event or raises. It is merged into the exception properties at the single capture boundary (`lib/posthog/client.rb:451`). Re-checked at `c08fd1b`, defects (1)–(4) above all still hold: `grep -rn 'synthetic\|exception_level' lib/` still returns nothing, `chain_mechanism` still merges `root_mechanism` into nested entries (`lib/posthog/exception_capture.rb:60-69`), and `capture_exception` still merges `additional_properties` last. The row stays ❌.
- **Backwards compatibility:** Backward-compatible for (1), (2), and (3) — omitting a nested `handled` that was never independently known, and adding `synthetic`/`$exception_level`, only make the envelope more accurate; no public signature changes. **Breaking for (4)** in the strict sense: callers currently relying on `additional_properties` to hand-override `$exception_list` would stop being able to, but the spec classifies that override as something an SDK must not permit, so it should ship with the next major and be called out in the release notes.
- **Remediation:** (1) In `chain_mechanism`, build nested mechanisms from `{ 'type' => 'chained', 'source' => 'cause', 'parent_id' => ..., 'exception_id' => ... }` alone rather than merging `root_mechanism`, and let an integration supply a per-entry disposition explicitly when it has one. (2) Set `synthetic` on the entries the SDK actually knows about — `true` for `coerce_exception_input`'s string/non-exception path, `false` for a real `Exception` whose backtrace is used as-is. (3) Add `$exception_level` with the boundary default `error` for `capture_exception` and `fatal` for terminating boundaries, normalizing any integration-supplied severity through the spec's alias table. (4) Merge `additional_properties` **first** and let the SDK-owned `$exception_list`/`$exception_level`/`$exception_source` keys win, dropping any caller-supplied reserved key with a logged warning.

### n7 — Feature Flag Called Tracker (🟡 Partial)
- **Spec requires:** Dedup `$feature_flag_called` by `(flag, value, distinct_id, normalized groups)`; bounded eviction that "SHOULD evict the oldest or least-recently-used entries incrementally... SHOULD NOT clear the entire tracker, because doing so can flood analytics with duplicate `$feature_flag_called` events"; clear fully only on identity reset / shutdown. Minimal-event mode: when gated on by the server (`minimalFlagCalledEvents`/`minimal_flag_called_events`) and the flag's `has_experiment` is exactly `false`, reduce properties to an allowlist that — per the most recent sdk-specs fix (commit `b59e8b4`, "add session-attribution properties to minimal-event allowlist") — must include 10 session-attribution properties (`$referring_domain`, `utm_source`, `utm_medium`, `utm_campaign`, `utm_content`, `utm_term`, `gad_source`, `mc_cid`, `gclid`, `fbclid`) in addition to the pre-existing core properties, while still excluding `$referrer`.
- **SDK currently:** `MINIMAL_FLAG_CALLED_EVENT_PROPERTIES` (`client.rb:30-48`) contains 16 core properties (`$feature_flag`, `$feature_flag_response`, `$feature_flag_has_experiment`, `$feature_flag_id`, `$feature_flag_version`, `$feature_flag_reason`, `$feature_flag_request_id`, `$feature_flag_evaluated_at`, `$feature_flag_error`, `locally_evaluated`, `$groups`, `$process_person_profile`, `$session_id`, `$is_server`, `$lib`, `$lib_version`) but is **missing all 10 of the session-attribution properties** added by sdk-specs commit `b59e8b4` — none of `$referring_domain`, `utm_source`, `utm_medium`, `utm_campaign`, `utm_content`, `utm_term`, `gad_source`, `mc_cid`, `gclid`, `fbclid` are present (it does correctly exclude `$referrer`, but that's moot without the offsetting allowlist entries). Ruby's request-scoped `Internal::Context` mechanism (used by posthog-rails) allows arbitrary caller-supplied properties, including UTM/attribution values, to flow into captured events — these would be silently stripped by a minimized event, contradicting the spec's rationale that "a minimized event can be [a session's] first event; stripping these would silently null out the whole session's attribution." Separately, the outer dedupe cache `@distinct_id_has_sent_flag_calls` is a `SizeLimitedHash` (`utils.rb:148-162`), whose `[]=` does `clear if length >= @max_length` (`utils.rb:159`) before inserting — a **full wipe** of all tracked distinct_ids once the map reaches `Defaults::MAX_HASH_SIZE` (50,000), not incremental LRU eviction of a single oldest entry, contradicting the "SHOULD NOT clear the entire tracker" guidance (a SHOULD, not a SHALL). The per-distinct_id inner `SizeLimitedArray` (`utils.rb:167-180`) does correctly evict incrementally (`shift` on overflow) — only the outer hash has the full-clear behavior. Core gating logic is otherwise correct: minimization triggers only when `minimal_flag_called_events == true && has_experiment == false` (`client.rb:1062`, `feature_flag_evaluations.rb:198`), fails safe to the full event on any missing signal, and the gate persists through the `FlagDefinitionCacheProvider` round-trip (`feature_flags.rb:1244-1258`, `flag_definition_cache.rb`).
- **Backwards compatibility:** Backward-compatible for both fixes — adding entries to an allowlist only retains more data in minimized events (strictly additive, no removal); replacing full-`clear` with true LRU eviction is an internal memory-management change with no public API impact.
- **Remediation:** Add the 10 session-attribution property names from sdk-specs commit `b59e8b4` to `MINIMAL_FLAG_CALLED_EVENT_PROPERTIES` in `client.rb`. Separately, replace `SizeLimitedHash`'s full-`clear`-on-capacity behavior with incremental oldest-entry eviction (e.g. track insertion order and evict one entry per overflow, or switch to a proper LRU structure).



**Re-scored 2026-12-28 at `24d9cb3`. Still 🟡, and the gap grew on new spec text.**

- **Session-attribution properties — still missing.** `MINIMAL_FLAG_CALLED_EVENT_PROPERTIES`
  (`lib/posthog/client.rb`) gained one entry since the last audit, `$release_id`, and still carries
  none of `$referring_domain`, `utm_source`, `utm_medium`, `utm_campaign`, `utm_content`,
  `utm_term`, `gad_source`, `mc_cid`, `gclid` or `fbclid`.
- **New this cycle: the ingestion-input category is missing too.**
  [#281](https://github.com/PostHog/sdk-specs/pull/281) added a third allowlist category —
  `$geoip_disable`, `$ip`, `$cookieless_mode`, `$raw_user_agent`, `$host`, `$timezone` and
  `$cookieless_extra`, "each whenever the full event carries it"
  (`openspec/specs/feature-flag-called-tracker/spec.md:271`). None of the seven is on Ruby's
  allowlist. The consequence the spec names bites hardest on a server SDK: an app that attaches a
  visitor `$ip` loses it on a minimized flag call and the event is geolocated to the app server.
- **The outer dedupe cache still clears in full.** `SizeLimitedHash#[]=` (`lib/posthog/utils.rb`)
  still does `clear if length >= @max_length`, against the spec's "SHOULD NOT clear the entire
  tracker". Unchanged.
- **Backwards compatibility (both open items):** Backward-compatible — adding allowlist entries only
  retains more data in a minimized event, and LRU eviction is an internal change.

### n8 — Flush (🟡 Partial)
- **Spec requires:** `@both`. No-op on empty queue with no network call (matches); bypass `flush_at`/`flush_interval` and attempt delivery now (matches); acceptance scenario "Flush keeps events retryable when delivery fails": on a 503 (or other retryable failure), the call must not throw, and the failed event "should remain queued for retry."
- **SDK currently:** `Client#flush` (`client.rb:226-249`) correctly no-ops on an empty queue and bypasses batching intervals via `@worker.request_flush`. However, `SendWorker#run` (`send_worker.rb:58-77`) calls `send_batch` then unconditionally clears the in-flight batch in an `ensure` block (`send_worker.rb:69-73`: `begin send_batch ... ensure @lock.synchronize { @batch.clear } ... end`), regardless of whether `send_batch` succeeded. `Transport#send` (`transport.rb:68-94`) exhausts its own bounded retry budget (`@retries`, default from `Defaults::Request::RETRIES`) internally and returns a `Response` object on both success and terminal failure — it does not raise for a normal terminal failure, so `flush()` itself never throws (satisfying that half of the scenario). But once `Transport#send`'s internal retries are exhausted, the batch is gone: it is never re-added to `@queue`, so the failed event is **not** preserved for a later retry cycle, directly contradicting "the event named Save should remain queued for retry."
- **Backwards compatibility:** Breaking — re-enqueueing failed batches changes delivery/ordering semantics (potential duplicate-send on subsequent retry, unbounded-queue-growth risk during a sustained outage) that the current design doesn't guard against; should ship as an explicit opt-in mode rather than a silent default-behavior change.
- **Remediation:** On terminal (post-retry-budget) failure in `send_batch`, re-enqueue the batch's messages back onto `@queue` (respecting `max_queue_size`) instead of discarding them in the `ensure` block, ideally gated behind an opt-in flag to avoid surprising existing integrations that depend on today's drop-on-exhaustion behavior.



**Re-scored 2026-12-28 at `24d9cb3`. Still 🟡, but the half of the contract that moved is now this
SDK's strongest: posthog-ruby is the spec's worked example for natural-exit flush.**

- **Natural-exit flush — implemented, and written into the spec from this code.**
  [#309](https://github.com/PostHog/sdk-specs/pull/309) added "Server SDKs flush queued events when
  the process exits on its own" and [#331](https://github.com/PostHog/sdk-specs/pull/331) recorded
  Ruby's implementation in the per-SDK list (`openspec/specs/flush/spec.md:87`). 3.51.0 shipped
  `lib/posthog/internal/exit_flush.rb`: a process-wide `at_exit` that flushes every live client
  without tearing it down, re-arms when an event is captured after it ran, shares one 5s budget
  across runs, resets that budget in a forked child (`@pid != Process.pid`), and swallows a raising
  logger so the hook cannot change the exit status — which is the requirement's "Never fails the
  app." clause. It covers `exit`, SIGTERM and SIGINT, and not `exit!` or SIGKILL, exactly as the
  spec's own note says.
- **Retryability on terminal delivery failure — still open, and unchanged.** `SendWorker#run`
  (`lib/posthog/send_worker.rb`) still clears the in-flight batch in an `ensure` block regardless of
  whether `send_batch` returned `delivered`, so once `Transport#send` exhausts its retry budget the
  batch is dropped rather than left queued. The acceptance scenario "Flush keeps events retryable
  when delivery fails" still fails. The row stays 🟡 for this reason alone.

### n9 — Get Distinct ID (🟡 Partial)
- **Spec requires:** Spec's own `## Applicability` line says `client`, but the acceptance feature `get-distinct-id.feature` is tagged `@both` at the feature level (confirmed: `acceptance/public/get-distinct-id.feature:1`) and contains an explicit `@server` scenario: "Server SDKs do not expose ambient distinct id state" — `WHEN get distinct id is called on a server SDK THEN the SDK should report that no ambient distinct id is available." This models a defined, satisfiable server contract: server SDKs are expected to expose *some* callable answering this question, even if the answer is "no ambient id."
- **SDK currently:** No `get_distinct_id` method exists anywhere in the SDK — confirmed via `grep -rn "def get_distinct_id\|get_distinct_id" lib/` returning zero matches. There is no public, always-available symbol a caller can invoke to get the "no ambient id available" answer the `@server` scenario expects.
- **Backwards compatibility:** Backward-compatible — adding a `Client#get_distinct_id` that always returns `nil` (or a documented sentinel indicating "no ambient distinct id", since Ruby is stateless per call) is purely additive.
- **Remediation:** Add a public `Client#get_distinct_id` that returns `nil`/a "not available" sentinel, satisfying the `@server` scenario explicitly (mirrors the same gap and fix identified in posthog-python).


### n10 — Get Feature Flag Payload (❌ Fail, downgraded from ✅)
- **Spec requires:** `openspec/specs/get-feature-flag-payload/spec.md:161`, "Malformed serialized payloads return no payload" (new this cycle): "When a feature flag payload is represented as serialized JSON, the SDK SHALL decode it before exposing it as a payload value. If decoding fails, including for empty or whitespace-only serialized input, the SDK SHALL return the same sentinel used for a known flag with no payload ... and MUST NOT return the raw string or throw to the caller. Parse failures SHALL be logged through SDK diagnostics." The requirement explicitly supersedes the older "missing/unparsed payloads" wording that this row was previously scored ✅ against, and it also covers accessors that return serialized strings: "Serialized payloads SHALL be validated as JSON before public payload access, including accessors that return serialized strings without a typed decoding helper."
- **SDK currently:** two separate paths, both non-conforming. (a) The public `Client#get_feature_flag_payload` (`lib/posthog/client.rb:817-839`) delegates to `FeatureFlagsPoller#get_feature_flag_payload` (`lib/posthog/feature_flags.rb:442-472`), whose local branch returns `_compute_flag_payload_locally(...)` (`feature_flags.rb:1096-1107`) — a bare `snapshot[:flags_by_key].dig(key, :filters, :payloads, ...)` lookup with **no JSON decode and no validation at all**. A malformed payload is therefore handed to the caller verbatim as its raw serialized string, which is exactly the outcome the requirement names as impermissible; a whitespace-only payload likewise comes back as `"   "`. (b) The decoding helper that *is* used by the result-shaped and snapshot APIs, `FeatureFlagResult.parse_payload` (`lib/posthog/feature_flag_result.rb:69-79`), does attempt `JSON.parse` but its rescue clause returns the input unchanged: `rescue JSON::ParserError; payload; end` (`feature_flag_result.rb:76-78`) — again the raw string. Empty string is the one case handled correctly (`return nil if payload.empty?`, `feature_flag_result.rb:72`). Nothing is logged on either path. This single helper is the root cause shared with [n5], [n11], and [n12].
- **Backwards compatibility:** Needs deprecation path — integrations that today receive the raw string for a malformed payload (or rely on the undecoded local-path string) would begin receiving `nil`. That is the spec's required behavior and the current behavior is the defect, but it is an observable return-value change on a public (albeit already-deprecated) getter, so it should ship with the deprecation of `get_feature_flag_payload` rather than as a silent patch.
- **Remediation:** Change `FeatureFlagResult.parse_payload`'s rescue to log through the SDK logger and return `nil`, and treat a whitespace-only string as malformed rather than passing it through. Route `FeatureFlagsPoller#get_feature_flag_payload`'s local branch (and `get_feature_payloads`' remote branch) through the same helper so the deprecated getter and the snapshot accessor agree, as "Bulk payload decoding agrees with single-flag APIs" requires.


**Re-scored 2026-12-28 at `24d9cb3`: ❌ → ✅. Both non-conforming paths are fixed.**

- `FeatureFlagResult.parse_payload` (`lib/posthog/feature_flag_result.rb`) now rescues
  `JSON::ParserError` by logging `"[FEATURE FLAGS] Discarding a payload that is not valid JSON"` and
  returning `nil`, rather than returning the input unchanged.
- The deprecated getter's local branch is validated rather than passed through. `get_feature_flag_payload`
  (`lib/posthog/feature_flags.rb:596-613`) now ends in
  `FeatureFlagResult.validate_serialized_payload(response)`, which returns the serialized string only
  when `parse_payload` decodes it and `nil` otherwise — the spec's "accessors that return serialized
  strings" clause, met by validating instead of decoding, which is what that clause allows. The
  comment in the code states the reasoning in those terms.
- A whitespace-only payload is covered: `JSON.parse("   ")` raises, so it reads as no payload.
- **Still open on a sibling row:** the bulk map is the one payload path left unvalidated — see [n12].

### n11 — Get Feature Flag Result (🟡 Partial, downgraded from ✅)
- **Spec requires:** `openspec/specs/get-feature-flag-result/spec.md:196`, "Payload parse failures preserve flag evaluation results" (new this cycle): a structured flag result follows the `get-feature-flag-payload` decoding contract, so "A malformed payload SHALL be represented as no payload ... never as its raw serialized string", while the SDK "MUST NOT discard an otherwise valid flag result or alter its key, enabled state, variant, or valid metadata because payload decoding failed."
- **SDK currently:** the second half of the requirement — the important half — is satisfied. `FeatureFlagResult` (`lib/posthog/feature_flag_result.rb:53`) computes `parsed_payload = parse_payload(payload)` as one field among the others, so a payload that fails to decode cannot throw, cannot discard the result, and does not disturb `key`, `enabled`, `variant`, or the metadata; `get_feature_flag` and `is_feature_enabled` share the same construction path and are equally unaffected. The first half fails for the same single reason as [n10]: `parse_payload`'s `rescue JSON::ParserError; payload; end` (`feature_flag_result.rb:76-78`) surfaces the raw serialized string as the result's payload field instead of the no-payload sentinel. Scored 🟡 rather than ❌ because only the payload field of an otherwise correct result is wrong, where the payload-getter contract ([n10]) has the malformed string as its entire return value.
- **Backwards compatibility:** Needs deprecation path — same single-line change as [n10], with the same observable return-value shift for callers currently reading the raw string off the result.
- **Remediation:** Covered by the [n10] fix; no separate change is needed in `FeatureFlagResult` beyond that helper.


**Re-scored 2026-12-28 at `24d9cb3`: 🟡 → ✅.** The single-line cause this row shared with [n10] is
fixed, so a malformed payload now reaches the result as `nil` rather than as its raw serialized
string, and the second half of the requirement (an otherwise valid result is not discarded or
altered) was already satisfied and still is.

### n12 — Get Feature Flags And Payloads (❌ Fail, downgraded from ✅)
- **Spec requires:** `openspec/specs/get-feature-flags-and-payloads/spec.md:148`, "Bulk payload decoding agrees with single-flag APIs" (new this cycle): each payload in the bulk map follows the `get-feature-flag-payload` decoding contract independently; "Malformed, empty, or whitespace-only serialized payloads SHALL be treated as missing: the affected payload entry SHALL be omitted or contain the language's no-payload value ..., never the raw string", and a failure "MUST NOT discard the associated flag value, healthy sibling payloads, or the combined result."
- **SDK currently:** the isolation half is satisfied — `FeatureFlagsPoller#get_all_flags_and_payloads` (`lib/posthog/feature_flags.rb:351-380`) builds the payload map entry by entry inside a per-flag `begin`/`rescue`, so one bad flag cannot take out its siblings or the combined result. The decoding half is entirely absent: the map is filled with `payloads[flag[:key]] = match_payload if match_payload` (`feature_flags.rb:372-373`) where `match_payload` is the raw `_compute_flag_payload_locally` lookup (`feature_flags.rb:1096-1107`) — no `JSON.parse`, no validation, no logging. Every payload in the bulk result is therefore the raw serialized string from the definition, malformed ones included, so the bulk API also disagrees with the snapshot accessor (which at least attempts `JSON.parse` via `FeatureFlagResult.parse_payload`) — precisely the cross-API disagreement this requirement was written to close.
- **Backwards compatibility:** Needs deprecation path — bulk-map consumers currently receive serialized strings for *every* payload, valid ones included, so decoding them changes the value type of the whole map, not just the malformed entries. This should ship with the deprecation of the bulk getter in favor of `evaluate_flags`.
- **Remediation:** Route `get_all_flags_and_payloads`' per-flag payload through the fixed `FeatureFlagResult.parse_payload` from [n10] so bulk, single-flag, result-shaped, and snapshot reads all return the same decoded representation and the same `nil` for a malformed payload.


**Re-scored 2026-12-28 at `24d9cb3`. Still ❌, and it is now the only unvalidated payload path in the
SDK.** `FeatureFlagsPoller#get_all_flags_and_payloads` (`lib/posthog/feature_flags.rb:495-510`) still
fills the map with `payloads[flag[:key]] = match_payload if match_payload`, where `match_payload` is
the bare `_compute_flag_payload_locally` lookup (`feature_flags.rb:2056-2067`) — no decode, no
`validate_serialized_payload`, no logging. `Client#get_all_flags_and_payloads`
(`lib/posthog/client.rb:998-1026`) only strips internal keys from the response and adds no validation
of its own. So a malformed payload still comes back as its raw string from the bulk API while the
same payload now reads as absent through [n10]'s getter and [n11]'s result — the cross-API
disagreement this requirement was written to close, now with the disagreement pointing the other way.
The isolation half (one bad flag cannot take out its siblings) is still satisfied.

**Remediation (updated):** route the per-flag payload through `FeatureFlagResult.validate_serialized_payload`,
the same helper `get_feature_flag_payload` now ends in, so bulk and single-flag reads agree.

### n13 — Group Identify (🟡 Partial)
- **Spec requires:** `both` applicability, acceptance `@both`. "Group identify requires type and key" scenario: `WHEN group identify is called without a group key THEN no event named "$groupidentify" should be enqueued AND the SDK should record a validation warning` — drop + warn, not raise.
- **SDK currently:** `Client#group_identify` (`client.rb:432-438`) delegates to `FieldParser.parse_for_group_identify` (`field_parser.rb:74-98`), which calls `check_presence!(group_type, 'group type')` and `check_presence!(group_key, 'group_key')` (`field_parser.rb:79-80`) — both `raise ArgumentError` on nil/empty (`field_parser.rb:182-186`). Confirmed as tested, intentional behavior: `spec/posthog/client_spec.rb:1471` (`expect { client.group_identify({}) }.to raise_error(ArgumentError)`). This contradicts the acceptance scenario's drop-and-warn expectation; the happy-path event shape itself (`$group_type`/`$group_key`/`$group_set`, `field_parser.rb:88-97`) is correct and matches spec.
- **Backwards compatibility:** Breaking — the SDK's own test suite hard-asserts the raise; changing to drop+warn is an observable behavior change that should be deprecation-gated, not a silent flip.
- **Remediation:** Same remediation family as n1/n3: change `check_presence!` failures for `group_type`/`group_key` to log-and-drop instead of raising, on a deprecation timeline.


### n14 — Is Feature Enabled (withdrawn 2026-11-30)

**Resolved; the row is now ✅.** `FeatureFlagEvaluations#enabled?` — the canonical, non-deprecated
Ruby surface — now takes the caller default:
`def enabled?(key, default_value: nil)` (`lib/posthog/feature_flag_evaluations.rb:107-114`), with
`return !!default_value if flag.nil? && !default_value.nil?` ahead of the historical
`flag&.enabled ? true : false`. The three cases the requirement enumerates all reach that branch,
because failed remote records are kept in a separate `@failed_flags` map and never land in `@flags`
(`feature_flag_evaluations.rb:80-81`), so a failed record has no value and yields the default rather
than `false`. A flag that does have a value, including `false`, still wins. Omitting
`default_value:` preserves the old `false`, so the change is additive.

The deprecated `Client#is_feature_enabled` (`lib/posthog/client.rb:536-560`) still has no default and
still returns `nil` on a miss. That mirrors PHP, where
[#258](https://github.com/PostHog/sdk-specs/pull/258) recorded the deprecated facade as deliberately
left alone, so it is not scored as a gap here either. **Worth a spec edit, not an SDK change:** the
`is-feature-enabled` "Surface variants" bullet for Ruby still shows the deprecated
`is_feature_enabled(key, distinct_id, …)` signature with no default, exactly the staleness #258 fixed
for PHP. A reader checking Ruby against the contract would read the wrong surface. Raised under
"Scope decisions needed (human)" in `compliance/README.md`.

> **Was (2026-11-09, ❌ Fail):** neither `Client#is_feature_enabled` nor `FeatureFlagEvaluations#enabled?`
> accepted a `default_value`; `enabled?` collapsed every miss to a hardcoded `false`.

### n15 — Local Feature Flag Evaluator (🟡 Partial, downgraded from ✅)
- **Spec requires:** `openspec/specs/local-feature-flag-evaluator/spec.md` grew by ~929 lines this cycle. The requirement this SDK does not meet is "Experiment holdouts precede release conditions" (spec line 1012) with its companion "Holdout membership uses backend-compatible bucketing" (spec line 1048): before evaluating release conditions, the evaluator must consult `filters.holdout` and return the holdout outcome for a bucketing identity that falls inside `exclusion_percentage`.
- **SDK currently:** everything else in the expanded contract checks out, and several pieces are notably well done. `property_matching_version` is threaded through the atomic definition snapshot (`lib/posthog/feature_flags.rb:89-93`) into `match_property(..., property_matching_version:)` (`feature_flags.rb:690`) and `exact_property_match?` (`feature_flags.rb:677-686`), which implements the legacy aggregate-truthiness gate, the vacuous empty-filter-array case, and v2 ANY-membership over independently stringified members. The two lowercase families are correctly kept apart, which is the subtlest part of the new spec text: `exact`/`is_not` normalize through `property_string`'s full-Unicode `String#downcase` (`feature_flags.rb:670-675`), while the string-search family explicitly uses `String#downcase(:ascii)` (`feature_flags.rb:720-732`) — matching the spec's "MUST NOT use Unicode lowercase" carve-out for `icontains`/`starts_with`/`ends_with` and their negations. Presence semantics are right too: the `property_values.key?(key)` guard (`feature_flags.rb:707-711`) raises `InconclusiveMatchError` for an absent key before either presence operator runs, so `is_not_set` returns `false` only for a genuinely present key (including an explicit nil) and `is_set` returns `true` for any present key regardless of truthiness. **Holdouts are entirely absent:** `grep -rn 'holdout' lib/` returns zero matches, and `match_feature_flag_properties` (`feature_flags.rb:1109`) goes straight from the flag's `filters` to `flag_conditions = flag_filters[:groups]` with no holdout gate. A flag carrying an experiment holdout is therefore evaluated locally as though the holdout did not exist, silently disagreeing with the backend for every identity inside it — a correctness divergence, not a missing convenience.
- **Backwards compatibility:** Backward-compatible — `filters` hashes are stored whole by the definition loader, so `filters.holdout.id` and `filters.holdout.exclusion_percentage` already survive polling and shared-cache round trips untouched; adding the gate changes evaluated values only for flags that actually carry a holdout, where today's value is wrong.
- **Remediation:** In `match_feature_flag_properties`, read `flag_filters[:holdout]` before iterating `flag_conditions`; when present, hash the bucketing identity with the holdout's salt per "Holdout membership uses backend-compatible bucketing" and return the holdout outcome when the identity falls inside `exclusion_percentage`, keeping the percentage a float (the spec forbids truncating fractional percentages).

**Re-scored 2026-11-30 at `bba243b2` against four `local-feature-flag-evaluator` changes. Still 🟡;
one of the four is implemented, three are not.**

- **Unsupported property-filter types ([#245](https://github.com/PostHog/sdk-specs/pull/245)) —
  implemented** in 3.35.2. A filter whose `type` is not `person`, `group`, `cohort` or `flag` now
  raises `unsupported_definition` instead of being matched against a same-named caller property
  (`lib/posthog/feature_flags.rb:873-895`), a later condition can still decide the flag, and the
  reason reaches the unresolved-flag warning (`:1888-1895`). A missing, null or empty `type` keeps
  its person-filter handling, as the requirement allows.
- **Known-absent property keys ([#233](https://github.com/PostHog/sdk-specs/pull/233)) and the
  condition-value rule ([#239](https://github.com/PostHog/sdk-specs/pull/239)) — absent.**
  `grep -rn 'known_absent' lib/` returns zero matches: no known-absence input on `evaluate_flags` or
  the single-flag getters, no operator table for a listed key, and no
  `person_property_keys_known_absent` / `group_property_keys_known_absent` on the `/flags/?v=2` body
  (`lib/posthog/feature_flags.rb:1912`).
- **A dependency is evaluated in the caller's context, not its own
  ([#246](https://github.com/PostHog/sdk-specs/pull/246)) — not implemented, and this SDK is where
  the spec change was found.** The proposal records it as discovered while reviewing
  [posthog-ruby#369](https://github.com/PostHog/posthog-ruby/pull/369), and the code still shows it:
  `match_feature_flag_properties(dep_flag, distinct_id, properties, …)`
  (`lib/posthog/feature_flags.rb:1234-1241`) re-enters the evaluator for the referenced flag with the
  **calling** condition's `distinct_id` and property map, with no branch on the dependency's own
  `aggregation_group_type_index`. So a person-aggregated flag that depends on a group-aggregated flag
  evaluates the group flag against person properties and hashes the distinct id — a local `true` that
  `/flags` answers `false`, with no remote fallback to correct it. posthog-php mitigates the same
  shape for holdout-carrying dependencies; ruby has no such guard.
- **Flag-level group aggregation.** `_compute_flag_locally` resolves the flag's group name and
  properties before entering the condition loop (`lib/posthog/feature_flags.rb:1423-1445`), so the
  per-condition skip the requirement now asks for — a condition whose effective aggregation has no
  usable group key does not match, while the **remaining conditions still evaluate** — is not
  expressed. There is also no `missing_context` holdout carve-out for a flag-level group without a
  usable key.

**Backwards compatibility (the three open items):** Backward-compatible. All three change only
answers that disagree with `/flags` today, or add optional input.

**Remediation (the three open items):** In the dependency branch at
`lib/posthog/feature_flags.rb:1234`, resolve the referenced flag's own aggregation, group properties
and bucketing key from the call's `groups`/`group_properties` before re-entering, as
`_compute_flag_locally` already does for a directly-read flag. Move the flag-level group resolution
into the condition loop so a condition with no usable key is skipped rather than deciding the flag.
Accept an optional known-absence listing, consult it before the condition value is parsed, and send
it on the `/flags/?v=2` fallback.


**Re-scored 2026-12-28 at `24d9cb3`: 🟡 → ✅. Every open item from the two previous audits is closed,
and the three local-evaluator requirements added since are met.**

- **Experiment holdouts — implemented.** `lib/posthog/feature_flags.rb:2085-2099` reads
  `flag_filters[:holdout]` before the condition loop and returns `holdout_variant_for(holdout, …)`
  when the bucketing identity falls inside it, bucketing on the device id when the flag is
  device-bucketed. The `missing_context` carve-out the spec asks for is there too: a holdout
  bucketed on a group key that the caller did not pass raises `InconclusiveMatchError` with that
  reason (`:2036-2041`) rather than deciding the flag.
- **A dependency is evaluated in its own context — implemented.**
  `evaluate_flag_dependency`/`evaluate_flag_dependency_value` (`feature_flags.rb:1548-1620`) now
  evaluate the referenced flag "like a standalone flag, with its own aggregation, bucketing
  identifier and properties, as the flags service does" — the SDK where
  [#246](https://github.com/PostHog/sdk-specs/pull/246) was found now implements it. The surrounding
  `DependencyEvaluation` bookkeeping adds cycle detection, a depth limit and a resolution-version
  guard.
- **Known-absent property keys — implemented end to end.** `lib/posthog/known_absent_property_keys.rb`
  is a new file carrying the `MAX_KEYS = 1000` cap, the six matching operators
  (`is_not_set`, `is_not`, `not_icontains`, `not_starts_with`, `not_ends_with`, `not_regex`), the
  `__posthog_person_metadata__` prefix carve-out, and per-group-type scoping. It is accepted on the
  public getters and on `evaluate_flags` (`client.rb:567-568`, `:639-640`), consulted during local
  matching, and sent on the remote fallback body as `person_property_keys_known_absent` /
  `group_property_keys_known_absent` (`feature_flags.rb:313`).
- **Per-condition group aggregation — implemented.** `feature_flags.rb:2108-2142` resolves each
  condition's own `aggregation_group_type_index`, skips a condition whose group has no usable key
  with `next` so later conditions still run, and routes a person condition under a group flag back to
  the person's properties and distinct id.
- **New since the last audit, and met:** device-bucketed conditions that the hash cannot decide
  without a device id ([#289](https://github.com/PostHog/sdk-specs/pull/289)) are inconclusive once
  their filters match (`feature_flags.rb:2145-2155`), and the "check every filter in a condition
  before deferring" rule ([#234](https://github.com/PostHog/sdk-specs/pull/234)) is honored — a
  group condition with missing group properties lets each filter decide rather than skipping the
  condition (`feature_flags.rb:2135-2141`), and an inconclusive condition records its reason and
  lets the remaining conditions run.
- **The project-timezone requirement does not bite here.**
  [#305](https://github.com/PostHog/sdk-specs/pull/305)'s "Date criteria compare normalized instants
  in the effective timezone" says date-only and naive values "SHALL use the project/team timezone
  **when available to the evaluator** and UTC otherwise"
  (`openspec/specs/local-feature-flag-evaluator/spec.md:1205`). posthog-ruby retains no timezone, so
  the evaluator is in the "otherwise" branch and conforms. The defect is one layer down, in the
  loader that never retains the field — scored on [n24], not here. Fixing [n24] will put this row
  back in scope for the timezone rules, so the two should land together.

### n16 — Logs (🟡 Partial)
- **Spec requires:** A `captureLog`/logger API producing OTLP-shaped log records (six severity levels including `trace`) shipped via `POST {host}/i/v1/logs` with the project token as a URL query parameter, batching/rate-capping, and `feature_flags`-array context enrichment alongside distinct-id/session-id correlation.
- **SDK currently: gem-boundary split is the critical fact.** The **core `posthog-ruby` gem has no Logs capability at all** — `grep -rln "capture_log\|i/v1/logs\|severityNumber\|severity_number" lib/` returns zero matches; `lib/posthog/logging.rb` is exclusively internal SDK diagnostic logging (prefixes messages with the SDK's own log prefix), unrelated to the product Logs capability. A plain-Ruby, Sinatra, or Sidekiq-only app using core `posthog-ruby` (no Rails) gets no Logs feature whatsoever. The separate **`posthog-rails` gem** (`posthog-rails/lib/posthog/rails/logs/`) does implement an opt-in OTLP logs pipeline, but as a `Logger` subclass (`logs/appender.rb`) riding on third-party `opentelemetry-logs-sdk`/`opentelemetry-exporter-otlp-logs` gems rather than a bespoke `captureLog` facade on the PostHog client itself — a materially different public API shape than the spec's documented capture API. Within that Rails-only path: severity mapping (`logs/severity.rb`) correctly maps debug/info/warn/error/fatal to OTLP severity numbers 5/9/13/17/21 with an unknown→info fallback, but the spec's six-level model includes `trace`(=1), which Ruby's five-level `Logger`-subclass design has no slot for. Endpoint construction (`logs/setup.rb:207-210`, `logs_endpoint`) correctly builds `{host}/i/v1/logs`, but authenticates via an `Authorization: Bearer` header (`logs/setup.rb:174`) rather than the spec's `?token={projectApiKey}` query parameter. Auto-attached context (`logs/appender.rb`) stamps `posthogDistinctId`/`sessionId` but omits the spec-mandated `feature_flags` array. Rate-capping (`logs/rate_limiter.rb`, 60s window, default 6,000/min, `logs/configuration.rb`) matches the spec's intent closely. A `before_send`-on-exception path drops the record entirely rather than the spec's "swallow the hook error, keep the prior value" — a deliberate, documented deviation. Batching/retry/wire-format is delegated entirely to the third-party OTel exporter, not built to this spec's own batching/retry contract, and is unverifiable in detail from this repo since the OTel gems aren't vendored.
- **Backwards compatibility:** Backward-compatible for the additive fixes (adding `feature_flags` to the auto-attached attributes, adding a `trace` severity mapping). The auth-header-vs-query-param mismatch needs verification against what PostHog's `/i/v1/logs` endpoint actually accepts before changing, since flipping it blindly could break currently-working Rails integrations if the endpoint only validates one form. Building a core-gem Logs capability (independent of Rails/OTel) is a large net-new addition, not a modification of existing behavior.
- **Remediation:** Prioritize: (1) document clearly that Logs support requires the separate `posthog-rails` gem — core `posthog-ruby` users have no path to this feature today; (2) add `feature_flags` to the Rails appender's auto-attached attributes; (3) add a `trace`-level severity mapping; (4) verify and, if needed, align the auth mechanism with `/i/v1/logs`'s actual accepted contract.


### n17 — Set/Reset Person/Group Properties For Flags (❌ Fail, all four contracts)
- **Spec requires:** Each of these four specs' own `## Applicability` line says `client` ("Server SDKs usually take person/group properties directly on each flag-evaluation call instead of maintaining a persistent local override store"). However, all four acceptance feature files (`set-person-properties-for-flags.feature`, `set-group-properties-for-flags.feature`, `reset-person-properties-for-flags.feature`, `reset-group-properties-for-flags.feature`) are tagged `@both` at the feature level and on every individual scenario, with concrete, generically-written scenarios (e.g. "set person properties for flags is called with properties... THEN person properties for flags should include...", "...flag reloads... THEN the feature flag request should include person property X") that make no client-only assumption and are mechanically satisfiable server-side. Per this audit's instructions to weight acceptance-test precision over stale spec prose (matching the precedent already set in the posthog-python compliance audit for these same four contracts), these are treated as in-scope-but-unimplemented rather than N/A.
- **SDK currently:** `grep -rn "properties_for_flags" lib/ posthog-rails/` returns zero matches for all four. `person_properties`/`group_properties` exist only as per-call keyword arguments on `is_feature_enabled`/`get_feature_flag`/`get_all_flags`/`evaluate_flags` (e.g. `client.rb:479`, `client.rb:616`) — the spec's own documented server-side *alternative*, but architecturally distinct from a *persistent* override store that automatically applies to all subsequent evaluation calls without the caller re-passing it on every call, which is what the acceptance scenarios test. There is no persistent override cache and no `set_person_properties_for_flags`/`set_group_properties_for_flags`/`reset_person_properties_for_flags`/`reset_group_properties_for_flags` method anywhere in the SDK.
- **Backwards compatibility:** Backward-compatible — a new opt-in stateful override store (e.g. scoped to `Internal::Context`, mirroring its existing per-request/fiber-local pattern) would be purely additive; no existing call signature needs to change.
- **Remediation:** Add `set_person_properties_for_flags()`/`set_group_properties_for_flags()`/`reset_person_properties_for_flags()`/`reset_group_properties_for_flags()` on `Client`, backed by a context-scoped override store consulted by the flag-evaluation call sites as a default, mergeable with (and overridable by) explicit per-call `person_properties:`/`group_properties:`. Also worth flagging upstream to sdk-specs maintainers: the spec-prose `Applicability: client` and the acceptance files' `@both` tags are inconsistent and should be reconciled.


### n18 — Retry Queue (🟡 Partial)
- **Spec requires:** `both`. In-memory queue with backpressure/drop-when-full and a capacity warning; flush on size/timer/explicit trigger; classify retryable (network errors, 5xx, 408, 429) vs. non-retryable (other 4xx) failures; retryable failures keep the same events queued for a later, separate flush attempt; success removal by stable identity, not index, so events captured concurrently while a batch is in flight are not mistaken for the just-sent batch and dropped.
- **SDK currently:** In-memory `Queue.new` per client (`client.rb:139`), bounded by `@max_queue_size` (default `Defaults::Queue::MAX_SIZE`); full-queue enqueue attempts are dropped with a logged warning (`client.rb:1120-1140`, `enqueue`) — matches the capacity-warning requirement. `Transport#should_retry_request?` (`transport.rb:107-116`) correctly classifies 5xx/408/429 as retryable and other 4xx as terminal (logged, not retried). Concurrent-capture-during-flush safety is naturally satisfied by Ruby's `Queue#pop`, which removes by dequeue rather than by index, so events enqueued mid-flush cannot be confused with the in-flight batch. Gap: once a batch is dequeued via `SendWorker#build_batch`/`consume_message_from_queue!` (`send_worker.rb:138-166`) and handed to `Transport#send`, `Transport#send` performs its own bounded in-request retry loop (`retry_with_backoff`, `transport.rb:125-144`, honoring `Retry-After` via `parse_retry_after`, `transport.rb:154-165`) but once that retry budget (`@retries`) is exhausted, the batch is not returned to `@queue` for a later, independent flush cycle — `SendWorker#run`'s `ensure @batch.clear` (`send_worker.rb:69-73`) discards it unconditionally, matching the same drop-on-exhaustion behavior noted under Flush (n8). This is the identical underlying root cause as n8, viewed from the retry-queue contract's angle.
- **Backwards compatibility:** Needs deprecation path — converting to a true requeue-on-exhaustion model changes `on_error` callback timing/frequency and worker-loop blocking semantics, an observable change for integrations that depend on today's timing.
- **Remediation:** Same fix as n8: re-enqueue the batch (respecting `max_queue_size`) on terminal transport failure instead of discarding it in `SendWorker#run`'s `ensure` block, behind an opt-in flag given the existing behavior is relied upon today.


### n19 — Setup (✅ Pass)
- **Spec requires:** Spec's own `## Applicability` line says `client` ("Server SDKs generally use constructors or per-call clients instead"), and the acceptance file (`acceptance/public/setup.feature`) is tagged `@client`-only with no scenario override — so this contract could reasonably be scored N/A, matching how the posthog-node compliance audit treated its own (architecturally simpler) constructor. However, the spec's behavior list includes "prevent accidental double initialization... most audited SDKs treat repeated setup of the same singleton/instance as a no-op with logging/warnings" and "initialize or bind core subsystems" — behaviors Ruby's constructor genuinely, non-trivially implements.
- **SDK currently:** `Client.new` (`client.rb:123-213`) validates required config (`@api_key`/`@disabled` derivation, `client.rb:141-142`), defaults `host` (`normalize_host_option`, `client.rb:1152-1157`), and initializes every core subsystem the spec names: queue (`client.rb:139`), worker/transport (`client.rb:152-167`), and the feature-flag poller (`client.rb:190-203`). Critically, it also maintains a class-level `@instances_by_api_key` registry with mutex-protected increment/decrement (`client.rb:54-77`) that emits a warning when a second `Client` is constructed for the same API key (`client.rb:178-187`) — a genuine, working analog to the spec's "prevent accidental double initialization... with logging/warnings" requirement, going beyond what a bare constructor would need to do. This tips the contract to a substance-based Pass despite the acceptance file's `@client`-only tag, following the same "implemented beyond the spec's own stated scope" treatment other server-SDK audits have applied elsewhere (e.g. posthog-node's Debug contract).
- **Backwards compatibility:** N/A — no gap identified.
- **Remediation:** None required.



**Re-scored 2026-12-28 at `24d9cb3`: ✅ → 🟡, on new spec text rather than a regression.**
- **Spec now requires (new):** [#245](https://github.com/PostHog/sdk-specs/pull/245) changed this
  contract's applicability from `client` to `both` and added **Super properties at setup**: "Every
  PostHog SDK (both client and server) SHALL accept an optional map of super properties on its setup
  or initialization configuration surface, named `superProperties` adapted to platform naming
  conventions (`super_properties` in Python, PHP, **Ruby**, …)"
  (`openspec/specs/setup/spec.md:250`). The server clause is concrete: configured super properties
  "SHALL take effect immediately from client initialization on every event produced through the
  shared capture path", below ambient request context and caller properties in the layer order
  (`:262`, `:264`). A server SDK without a persistent `register()` store keeps them for the client's
  lifetime and need not expose `reset()`, so the requirement is small here.
- **SDK currently:** absent. `grep -rn 'super_properties\|superProperties' lib/` returns zero
  matches. `Client.new` (`lib/posthog/client.rb`) takes no such option, and the only way to put a
  property on every event today is the per-request `Internal::Context` or a `before_send` hook —
  neither of which is the configured store the requirement names. The constructor behavior that
  earned the previous ✅ (validation, subsystem binding, the mutex-guarded double-initialization
  warning at `client.rb:54-77`) is unchanged and still conforms.
- **The `POSTHOG_PROJECT_TOKEN` half is satisfied vacuously.** The same change requires that name
  *where* an SDK reads the token from the environment; posthog-ruby reads it only from code
  (`grep -rn "ENV\[" lib/posthog/client.rb` finds only `POSTHOG_RELEASE_ID`), which the requirement
  explicitly calls conformant.
- **Backwards compatibility:** Backward-compatible — a new optional `super_properties:` key on the
  constructor hash, merged beneath ambient context and caller properties in `FieldParser`, changes
  nothing for a caller that does not set it.
- **Remediation:** Accept `super_properties:` in `Client#initialize`, hold it for the client's
  lifetime, and merge it in the shared capture path below `Internal::Context` and above SDK-added
  defaults, honoring `capture`'s identify-style `$process_person_profile` exclusion and never letting
  a configured `token` override the project token.

### n20 — Tracing Headers (🟡 Partial)
- **Spec requires:** `both` applicability. Server-side responsibilities: request-scoped middleware extracting `X-POSTHOG-DISTINCT-ID`/`X-POSTHOG-SESSION-ID` case-insensitively into context; sanitize (trim/strip control chars/cap length); explicit call-site values take precedence over context; personless-capture fallback (random `distinct_id` + `$process_person_profile=false`) when no identity is resolvable anywhere; **"Require identity for feature-flag evaluation. If server-side feature-flag evaluation... is called with no explicit distinct id and request context also has no distinct id, the SDK MUST return an empty/no-op evaluation result and MUST NOT make a feature-flag request or emit `$feature_flag_called` events."**; per-request isolation; headers never used for auth.
- **SDK currently:** `Internal::Context` (`internal/context.rb`) implements genuine per-request/fiber-local state via `ActiveSupport::IsolatedExecutionState` (when Rails is present) or `Thread.current` otherwise (`internal/context.rb:25-31`), satisfying request isolation. `posthog-rails`'s `TracingHeaders` module (`posthog-rails/lib/posthog/rails/tracing_headers.rb`) correctly extracts `X-POSTHOG-DISTINCT-ID`/`X-POSTHOG-SESSION-ID` case-insensitively (`header_candidates`, `tracing_headers.rb:51-55`, checking canonical/downcased/Rack-`HTTP_`-prefixed forms) and sanitizes (trim/strip control chars/cap at 1000 chars, `sanitize_header_value`, `tracing_headers.rb:16-23`). `Client#capture`'s `enrich_capture_attrs_with_context` (`client.rb:943-964`) correctly implements explicit-value precedence over context and the personless fallback (random UUID + `$process_person_profile: false`, `client.rb:958-963`) when no distinct_id is resolvable anywhere — this matches spec precisely for `capture`. **Gap:** none of the flag-evaluation methods consult `Internal::Context` at all — `is_feature_enabled`, `get_feature_flag`, `get_feature_flag_result`, `get_all_flags`, `get_feature_flag_payload`, and `get_all_flags_and_payloads` all take `distinct_id` as a required positional argument (e.g. `client.rb:476`, `client.rb:536`) with no context-fallback and no nil/blank-distinct_id no-op guard — calling one of these with `nil`/`''` either raises (via downstream `to_s`/hashing) or, worse, proceeds to make a real `/flags` HTTP request and can emit `$feature_flag_called`, contradicting the spec's `MUST NOT make a feature-flag request or emit $feature_flag_called events` requirement. Only the newer canonical `evaluate_flags` (`client.rb:614-740`) has any guard at all — a nil/empty `distinct_id` short-circuits to an empty snapshot (`client.rb:625-627`) — but even `evaluate_flags` does not fall back to `Internal::Context`'s ambient distinct_id when the explicit argument is absent; it only no-ops rather than resolving context first. Only Rails has this middleware; there is no Sinatra/Grape/plain-Rack-specific middleware, though `Internal::Context` and `TracingHeaders` are framework-agnostic enough to be wired up manually.
- **2026-11-09 re-verification — the span-context bridge added this cycle is implemented; the flag-evaluation gap above is unchanged.** [#129](https://github.com/PostHog/sdk-specs/pull/129) added five requirements for enriching application spans with analytics context. `PostHog::Internal::SpanContext` plus `PostHog::OTel::ContextSpanProcessor` (`lib/posthog/internal/span_context.rb`, `lib/posthog/otel/context_span_processor.rb`) satisfy them: enrichment happens at span start so a child span snapshots the IDs and keeps them after the request scope ends and after another request sets different ones; only `posthogDistinctId` and `sessionId` are written; a span that is not recording is skipped, so enrichment never creates a recording or changes a sampling decision; a key the span already carries is left alone, so explicit span attributes win; `nil`/empty IDs are skipped rather than generated; string values are duplicated and frozen before being attached, which is what keeps a captured value stable; and the whole body is wrapped in `rescue StandardError; nil` so a failed lookup leaves the request untouched. `apply_current` guards on `defined?(::OpenTelemetry::Trace)`, keeping the tracing dependency optional. Request isolation comes from the existing fiber-local `Internal::Context`. Re-checked at `c08fd1b`, the flag-evaluation identity gap recorded above is unchanged.
- **Backwards compatibility:** Backward-compatible — making `distinct_id` fall back to `Internal::Context.current&.distinct_id` when omitted/nil (with a no-op/empty-result guard when neither is present) on the legacy flag APIs, and adding the same context-fallback to `evaluate_flags`, are both purely additive; existing explicit-`distinct_id` call sites are unaffected.
- **Remediation:** Add `Internal::Context` fallback resolution to all flag-evaluation methods (`is_feature_enabled`, `get_feature_flag`, `get_feature_flag_result`, `get_all_flags`, `get_feature_flag_payload`, `get_all_flags_and_payloads`, `evaluate_flags`) so that when no explicit `distinct_id` is passed, the ambient request-context id is used if present; when neither is present, no-op (empty/nil result, no HTTP request, no `$feature_flag_called`) rather than raising or proceeding with a blank identity.

### n21 — MCP Analytics (🟡 Partial)

- **Spec requires:** `openspec/specs/mcp-analytics/spec.md`, `server` scope, an add-on package rather than a core client method. One-call observer-only instrumentation whose failures never reach the handler or the client; exactly one `$mcp_tool_call` per final outcome carrying the required `$mcp_tool_name`, `$mcp_is_error`, `$mcp_duration_ms`, `$mcp_source`, **`$mcp_interface`** and `$session_id`; failure capture with a low-cardinality `$mcp_error_type` and a sanitized `$mcp_error_message`; the cross-SDK-deterministic `$session_id` derivation; **client conversation ids read from a tool call's `_meta`** for ChatGPT (`openai/session`), OpenAI Codex (`sessionId`) and VS Code (`vscode.conversationId`), each gated on that row's client-recognition rule and each winning over a conversation handle ([#175](https://github.com/PostHog/sdk-specs/pull/175), [#176](https://github.com/PostHog/sdk-specs/pull/176)); bounded per-session state; and tool arguments, results and error text relayed **after the credential passes only**, with no pattern-based personal-data pass ([#194](https://github.com/PostHog/sdk-specs/pull/194), which reverted the payload half of [#190](https://github.com/PostHog/sdk-specs/pull/190)).
- **This row is new, and the spec's applicability table disagrees with the shipped code.** That table still records posthog-ruby as **"not yet"** (`openspec/specs/mcp-analytics/spec.md:26`), but `lib/posthog/mcp/` is a 3,798-line package across 22 files — `instrumentation.rb`, `server_extension.rb`, `rack_middleware.rb`, `session.rb`, `session_token.rb`, `sanitization.rb`, `truncation.rb`, `event_builder.rb`, `tools.rb`, `intent.rb`, `identity.rb` and more — and it grew again this cycle (`lib/posthog/mcp/` is +151/−52 since `185060a`). The 2026-09-28 audit treated the subtree as out of scope on the strength of that table. This audit scores it, because the contract plainly describes what the package does; **the table is the thing that needs updating.** See "Needs a human" in `compliance/README.md`.
- **SDK currently:** Substantial and broadly on-contract. The package emits `$mcp_tool_call`, `$mcp_unknown_tool`, `$mcp_initialize`, `$mcp_tools_list`, `$mcp_prompts_list`, `$mcp_prompt_get`, `$mcp_resources_list`, `$mcp_resource_read` and `$mcp_missing_capability`, and carries `$mcp_source`, `$mcp_is_error`, `$mcp_duration_ms`, `$mcp_tool_name`, `$mcp_resource_name`, `$mcp_tool_description`, `$mcp_tool_category`, `$mcp_error_type`, `$mcp_error_message`, `$mcp_intent`, `$mcp_intent_source`, `$mcp_llm_model`, `$mcp_llm_model_source`, `$mcp_conversation_id`, `$mcp_listed_tool_names`, `$mcp_parameters`, `$mcp_response`, and the full client/server identity set (`$mcp_client_name`, `$mcp_client_version`, `$mcp_client_user_agent`, `$mcp_protocol_version`, `$mcp_server_name`, `$mcp_server_version`, `$mcp_vendor_client`). It has a before-send hook (`lib/posthog/mcp/options.rb`, `sink.rb`), a feedback surface (`analytics.rb`, `tools.rb`), session derivation and a PostHog session token (`session.rb`, `session_token.rb`), and dedicated sanitization and truncation modules. **Three gaps found.** (1) **`$mcp_interface` is never emitted** — it is `required` on every event in the property reference, and `grep -rn 'mcp_interface' lib/posthog/mcp/` returns zero matches, so every Ruby MCP event is missing a required property that distinguishes an MCP server from the reserved `webmcp` value. (2) **No client conversation ids.** `grep -rn 'openai/session\|vscode.conversationId\|codex-mcp-client\|Visual Studio Code' lib/posthog/mcp/` returns zero matches, so the first-match-wins rung that [#175](https://github.com/PostHog/sdk-specs/pull/175) and [#176](https://github.com/PostHog/sdk-specs/pull/176) put *above* the conversation handle is absent: a ChatGPT or Codex client that names its own conversation is grouped by handle or transport instead, and a handle-free client still gets `conversation_id` advertised and a handle minted. (3) **`$mcp_input_required`, `$mcp_error_status`, `$mcp_input_keys`, `$mcp_input_aliases_used` and `$mcp_server_build` are absent.** The first is a `SHOULD`, the rest are `MAY`s, so only `$mcp_input_required` counts against the row. The payload-handling position [#194](https://github.com/PostHog/sdk-specs/pull/194) settled on — relay after credential redaction, no pattern-based personal-data pass — is what `sanitization.rb` already does, so this cycle's reversal costs Ruby nothing.
- **Backwards compatibility:** Backward-compatible for all three. `$mcp_interface` is a new property on events the package already builds. Reading client conversation ids adds a rung above the existing handle resolution; it changes which `$session_id` some calls get, but only for clients that send an id today and are being grouped worse without it, and it adds nothing the MCP client can see. `$mcp_input_required` is a new optional event.
- **Remediation:** (1) Add `$mcp_interface` with the value `"mcp"` to the shared property set in `lib/posthog/mcp/event_builder.rb`/`constants.rb` so it lands on every event including the `$exception` side-car. (2) Implement the "Session identity" client table in `lib/posthog/mcp/conversation_id.rb`: recognize the three clients by `User-Agent` (or client name, case-insensitively, in table order), read only that row's `_meta` key, derive `$session_id` from `"<key>:<value>"` with the existing FNV-1a derivation, never send the raw value, suppress `$mcp_conversation_id` on a call that carries one, and treat ChatGPT as handle-free. (3) Emit `$mcp_input_required` with `$mcp_input_request_methods` for an `input_required` round, which is also what keeps the retry's `$mcp_tool_call` duration honest.

**Re-scored 2026-11-30 at `bba243b2`. Still 🟡, but two of the three recorded gaps are closed and
this is the largest single-cycle improvement any SDK has made on this contract.**

- **Client conversation ids — implemented in full, and this is now the matrix's reference.** 3.36.0
  added `lib/posthog/mcp/client_conversation.rb`, whose `ROWS` table is the spec's "Client
  conversation ids" table row for row and in order: ChatGPT
  (`%r{\Aopenai-mcp/[^\s(]*\s*\(\s*chatgpt\s*[;,)]}i`, `openai/session`, handle-free), other OpenAI
  clients (`%r{\Aopenai-mcp/}i`, same key, fallback handle), Codex (`sessionId`, UUID),
  VS Code (`vscode.conversationId`, UUID), Claude (`com.anthropic/session`) and Cursor
  (`gen_ai.conversation.id`) — the last two from
  [#261](https://github.com/PostHog/sdk-specs/pull/261), merged four days before this audit. The
  value shapes match (`PRINTABLE_ASCII = /\A[\x20-\x7e]{1,128}\z/`, UUIDs lowercased with the nil
  UUID excluded), `recognize` is first-match-wins, `read` derives the session from
  `"#{row.key}:#{id}"` exactly as the spec specifies, and `redacted_keys` strips the id from what the
  host's `identify`/`event_properties` callbacks and `$mcp_parameters` see, so the raw value is never
  sent. Only ChatGPT is handle-free. Gap (2) of the previous audit is closed.
- **`$mcp_session_source` — implemented.** `Property::SESSION_SOURCE` (`constants.rb:72`) is set on
  every event (`event_builder.rb:50`), with the internal `token`/`mcp` states mapped to the spec's
  `transport` (`WIRE_SESSION_SOURCES`, `event_builder.rb:11`). The in-tool custom event rule from
  [#227](https://github.com/PostHog/sdk-specs/pull/227) is also satisfied: a custom event captured
  during a tool call carries that call's session and identity rather than the server instance's last
  one, and 3.35.5's stdio change rotates a connection's session on the first tool call 30 minutes or
  more after the previous one ended, with listings no longer keeping it alive.
- **`flush()` — now conforms** ([#249](https://github.com/PostHog/sdk-specs/pull/249)). The spec's
  named residual gap was that `Analytics#flush` neither rescued a failed client flush nor passed
  `Client#flush`'s `timeout:`. 3.35.3 fixed both: `lib/posthog/mcp/analytics.rb:60-74` calls
  `client.flush(timeout: FLUSH_TIMEOUT_SECONDS)`, warns rather than raises when it returns `false`,
  and wraps the whole thing in `rescue StandardError`. Ruby's sink captures synchronously, so there
  is nothing pending to wait for first.
- **Still open: `$mcp_interface` is never emitted.** `grep -rn 'mcp_interface' lib/` still returns
  zero matches. It is `required` on every event in the property reference, and it is the property
  that distinguishes an MCP server from the reserved `webmcp` value, so every Ruby MCP event is
  missing it. This is now the only `required`-tier gap on the row.
- **Still open: `$mcp_input_required` (a `SHOULD`).** `grep -rn 'input_required' lib/posthog/mcp/`
  returns zero matches.

**Backwards compatibility (the two open items):** Backward-compatible — `$mcp_interface` is a new
property on events the package already builds, and `$mcp_input_required` is a new optional event.

**Remediation (the two open items):** Add `$mcp_interface` with the value `"mcp"` to the shared
property set in `lib/posthog/mcp/event_builder.rb` so it lands on every event including the
`$exception` side-car; emit `$mcp_input_required` per `input_required` round.


**Re-scored 2026-12-28 at `24d9cb3`. Still 🟡: one previously open item closed, one still open, one
new gap from this cycle's spec text.**

- **`$mcp_input_required` — implemented.** `Property::INPUT_REQUIRED = '$mcp_input_required'`
  (`lib/posthog/mcp/constants.rb:40`) with the `mcp:input_required` round marker
  (`constants.rb:90`) and a dedicated `lib/posthog/mcp/input_required.rb`. The previous audit's
  `SHOULD`-tier gap is closed.
- **Declared client capabilities ([#307](https://github.com/PostHog/sdk-specs/pull/307)) —
  implemented**, in `lib/posthog/mcp/client_capabilities.rb`.
- **Still open: `$mcp_interface` is never emitted.** `grep -rn 'mcp_interface' lib/` still returns
  zero matches. It is `required` on every event in the property reference and is what distinguishes
  an MCP server from the reserved `webmcp` value, so this remains the row's only `required`-tier gap
  and the reason it is not ✅.
- **New gap: MCP tasks ([#335](https://github.com/PostHog/sdk-specs/pull/335), merged 2026-12-22).**
  The spec now says the SDK "SHOULD emit `$mcp_task_created`" for each task handle
  (`resultType: "task"`, or a 2025-11-25 `CreateTaskResult`) and SHOULD emit the finished call's
  `$mcp_tool_call` once with `$mcp_is_task: true`
  (`openspec/specs/mcp-analytics/spec.md:208-212`, `:1339`).
  `grep -rn 'mcp_task_created\|mcp_is_task' lib/posthog/mcp/` returns zero matches, so a tool call
  that returns a task handle is recorded as an ordinary call and the task's own creation is not
  recorded at all. Both are `SHOULD`s, so they are the same tier as the item that just closed.
- **Backwards compatibility (both open items):** Backward-compatible — `$mcp_interface` is a new
  property on events the package already builds, and the task events are new optional events on a
  result shape the instrumentation already sees.
- **Remediation (both open items):** Add `$mcp_interface` with the value `"mcp"` to the shared
  property set in `lib/posthog/mcp/event_builder.rb` so it lands on every event including the
  `$exception` side-car. Branch on a task-shaped tool result in `lib/posthog/mcp/instrumentation.rb`
  to emit `$mcp_task_created` with `$mcp_tool_name`, `$mcp_duration_ms` and `$mcp_parameters`, and
  stamp `$mcp_is_task: true` on the `$mcp_tool_call` the completed task produces.

### n22 — Emails (✅ Pass)

- **Spec requires:** `openspec/specs/emails/spec.md`, new to the matrix this cycle ([#159](https://github.com/PostHog/sdk-specs/pull/159), request body flattened by [#163](https://github.com/PostHog/sdk-specs/pull/163)). Applicability is **"Server SDKs only"**, unconditionally, so an unimplemented row on a server SDK is a ❌ — posthog-java's is. posthog-ruby implements it, in `lib/posthog/emails.rb` (518 new lines since `185060a`) plus `lib/posthog/email_error.rb`.
- **SDK currently:** Every requirement spot-checked against `c08fd1b` holds. **Send request** in `#163`'s flattened shape: `content(...)` builds `{template_id:, message_data:}` and `send` merges `to:` and, only when the caller passed one, `distinct_id:` (`lib/posthog/emails.rb:165-166,273`). **App host:** `us.i.posthog.com`, `us.posthog.com` and `app.posthog.com` map to `https://us.posthog.com`, `eu.i.posthog.com` and `eu.posthog.com` to `https://eu.posthog.com` (`:75-82`), resolved once in the constructor (`:112`), with a non-Cloud host and no caller-set `app_host` refused so an ingestion proxy never sees the secret key (`:23`). **Idempotency:** the header is built once per call as `idempotency_key || SecureRandom.uuid` (`:168`) *outside* the `with_retries` block (`:172`), so every attempt of one send carries the same UUID v4 key. **Defaults** match the spec table exactly: `REQUEST_TIMEOUT_SECONDS = 15` and `REQUEST_MAX_RETRIES = 2` (`lib/posthog/defaults.rb:29-32`). **Error names** reproduce the spec's table line for line — `missing_secret_key`/401 → `missing_api_key`, 400 → `validation_error`, 403 → `invalid_permission`, 404 → `not_found`, 409 `template_outdated` → `validation_error` and other 409 → `concurrent_idempotent_requests`, 422 `idempotency_key_reused` → `invalid_idempotent_request` and other 422 → `validation_error`, 429 `quota_limited` → `monthly_quota_exceeded` and other 429 → `rate_limit_exceeded`, 503 → `service_unavailable`, anything else → `application_error` (`lib/posthog/email_error.rb:42-53`). **Lifecycle:** `client_disabled` and `client_closed` are reported without sending (`:354,361`), and `close(timeout:)` waits for in-flight sends within the remaining timeout (`:201-202`). **Argument checks** run before any request and raise `ArgumentError`, which the "Argument error channel" requirement explicitly permits for a raising SDK ("MAY … raise the language's argument error", and "MAY keep argument errors as native exceptions").
- **Backwards compatibility:** Not applicable — no deviation found.
- **Remediation:** None. As with posthog-php, the gem also ships the **code-content form** (`template_key` with `subject`/`html`/`text`) and `capture_engagement` (`lib/posthog/emails.rb:157-158`), which the spec currently lists under "Not covered … which the send API does not accept yet" — extra surface rather than a deviation, and the subject of the open [#191](https://github.com/PostHog/sdk-specs/pull/191).


### n23 — Get Remote Config Payload (🟡 Partial, new row)

- **Spec requires:** `openspec/specs/get-remote-config-payload/spec.md`, **server SDKs only**, naming
  `get_remote_config_payload(flag_key)` as Ruby's surface. One `GET
  {host}/api/projects/@current/feature_flags/{flag key}/remote_config?token={project token}` with
  `Authorization: Bearer {secret key}`, no distinct id, no caching, no events. The flag key SHALL stay
  one path segment (encode it, or refuse it). A disabled client or a blank project token SHALL send no
  request; a secret key that is absent, empty or whitespace-only counts as missing and SHALL send no
  request. The body SHALL be decoded as JSON and, when that yields a string, parsed once more; a
  string that is not JSON SHALL come back unchanged. An empty 2xx body SHOULD give no result and
  report no failure. A request that does not complete SHALL give no result and **SHALL NOT raise**.
- **SDK currently:** `Client#get_remote_config_payload(flag_key)` (`lib/posthog/client.rb:565-569`)
  delegates to `FeatureFlagsPoller#_request_remote_config_payload`
  (`lib/posthog/feature_flags.rb:1926-1934`). The route, the `token` query, the `Authorization: Bearer`
  header and the absence of a distinct id are all correct, and the call caches nothing and captures
  nothing. **Of the four implementations of this capability scored so far, this is the weakest**;
  five requirements are not met. (1) **No secret key check.** There is no guard at all, so a client
  created without `secret_key` sends `Authorization: Bearer ` and makes the request the spec forbids.
  The only guard is `return nil if @disabled` (`client.rb:566`), and a blank project token is not
  checked either. (2) **The flag key is interpolated raw** into `URI("#{@host}/api/projects/@current/feature_flags/#{flag_key}/remote_config")`
  (`feature_flags.rb:1927`), so `a/b` adds a path segment, `a#b` truncates the path at the fragment,
  and a key containing a space raises `URI::InvalidURIError` out of the method — there is no `rescue`
  on this path. (3) **The payload is polluted.** `_request` merges `{ status: <code> }` into any Hash
  it decodes (`feature_flags.rb:1985-1990`), so a flag whose payload is a JSON object comes back with
  a `:status` key the payload never had. (4) **No second JSON parse.** A body that decodes to a JSON
  string — which is what the endpoint actually sends — is returned as its raw JSON *text* rather than
  the decoded payload. (5) **An empty 2xx body, the normal answer for a flag with no payload,**
  raises `JSON::ParserError` internally and returns the fabricated hash
  `{ error: 'Invalid JSON response', body: '', status: 200 }` (`feature_flags.rb:1992-1995`) instead
  of no result — a caller cannot distinguish it from a payload. A network failure that outlives the
  retries **re-raises** to the caller (`feature_flags.rb:2007,2013`), which "Request failure"
  forbids.
- **Backwards compatibility:** Backward-compatible. The method shipped recently and every change
  listed replaces a wrong or fabricated answer with the spec's one; no caller can be depending on a
  `:status` key injected into a flag payload, on an error hash standing in for "no payload", or on a
  `URI::InvalidURIError`.
- **Remediation:** Give this method its own small request path rather than sharing `_request`, whose
  `status`-merging and re-raising are shaped for the flags endpoints: guard on a blank project token
  and a blank-or-missing secret key (token first) with a warning and `nil`; refuse `''`, `'.'` and
  `'..'` and `ERB::Util.url_encode`/`CGI.escape`-style percent-encode the key into one segment;
  return `nil` for an empty 2xx body, a non-2xx status and any transport error, logging rather than
  raising; and `JSON.parse` the body, parsing a decoded String a second time and returning it
  unchanged when that fails. posthog-php's `Client::getRemoteConfigPayload()` is a close model.

### n24 — Flag Definition Loader (🟡 Partial, downgraded from ✅ on 2026-12-28)
- **Spec requires:** `openspec/specs/flag-definition-loader/spec.md` gained three requirements since this row was last scored ✅. (1) **Definition snapshots retain the project's timezone** ([#305](https://github.com/PostHog/sdk-specs/pull/305), spec line 608): the loader SHALL deserialize the feed's top-level `timezone` — the IANA name the flags service reads dates in — retain it with the snapshot under the same replacement and preservation rules as `property_matching_version`, write it unchanged in a top-level `timezone` field in anything handed to a flag definition cache provider, omit the field when the feed had none, and take a cached `timezone` as the feed's. An unknown timezone SHALL NOT fail the load. (2) **A 30s default, 5s minimum and 0 to disable polling** ([#323](https://github.com/PostHog/sdk-specs/pull/323)). (3) **Bounded, serialized cache-provider calls** and the workload-token load path ([#314](https://github.com/PostHog/sdk-specs/pull/314)).
- **SDK currently:** two of the three are met, the timezone one is not. **Met:** `Defaults::FeatureFlags::POLLING_INTERVAL_SECONDS = 30` and `MIN_POLLING_INTERVAL_SECONDS = 5` (`lib/posthog/defaults.rb:22-23`), and `resolve_polling_interval` (`lib/posthog/feature_flags.rb:2622-2650`) raises a sub-minimum value to 5 with a warning, treats `0` and an explicit `nil` as "disable automatic polling" while keeping manual reloads, and falls back to the default for a non-numeric value — the requirement row for row. The cache-provider bounding landed in 3.51.1: every `flag_definition_cache_provider` call, `shutdown` included, is given a 10s limit and calls are serialized one at a time, a timed-out call is logged and treated as an error with the documented per-operation fallbacks, and a non-`StandardError` escape no longer leaves `Client.new`, polling or `shutdown`. **Not met:** `grep -rniE 'timezone|project_timezone' lib/` returns zero matches. The snapshot built at `lib/posthog/feature_flags.rb:89-93` carries `flags`, `flags_by_key`, `group_type_mapping`, `cohorts`, `minimal_flag_called_events` and `property_matching_version` and no timezone, and `FlagDefinitionCacheProvider` (`lib/posthog/flag_definition_cache.rb:17-38`) documents and round-trips that same key set, so a `timezone` the feed sends is discarded on load and never written to a shared cache. The three new acceptance scenarios ("The cache round-trips the project's timezone", "Cached data without a timezone has none", "A timezone change alone replaces the snapshot") all fail.
- **Backwards compatibility:** Backward-compatible — retaining one more top-level field is additive. The cache format grows a key that an older reader ignores and a newer reader treats as absent, which is exactly the compatibility the requirement's "Cached data without a timezone has none" scenario describes; no public signature changes.
- **Remediation:** Deserialize the feed's top-level `timezone` in `load_feature_flags`, add it to the frozen snapshot hash alongside `property_matching_version` so the two are replaced atomically together, resolve it through `TZInfo`/`ActiveSupport::TimeZone` once per snapshot and treat an unresolvable or non-string value as an unknown timezone without failing the load, and add the raw value to the `FlagDefinitionCacheProvider` payload under a top-level `timezone`, omitted when the feed had none. [n15] then becomes the consumer of that value, so the two should ship together.

### n25 — Flag Rules V2 Local Evaluation (🟡 Partial, new row)
- **Spec requires:** `openspec/specs/flag-rules-v2-local-evaluation/spec.md`, `server` applicability — server SDKs that poll flag definitions and evaluate locally. A conforming implementation sends exactly one `v=2` on every definitions request (first load, each poll, manual reload and a conditional request carrying an ETag), reads the version 2 feed through a closed parser, evaluates config version 2 rules in order, routes conclusive/undecided/unsupported results through the existing fallback paths, reads dates in the project's timezone, sends the config version 2 attribution on `$feature_flag_called` and `$experiment_exposure`, and declares the harness capability only in a release both corpus replays pass for. The capability is **opt-in**: an SDK that does not meet every one of those requirements "SHALL NOT send a `v` parameter on a definitions request", because the flags service protects such an SDK by leaving config version 2 flags out of the legacy feed (spec line 25).
- **SDK currently:** posthog-ruby does not implement it and **abstains correctly**. Its definitions request is `URI("#{@host}/flags/definitions")` (`lib/posthog/feature_flags.rb:2973`) — no `v` parameter, and no option that could add one. There is no config version 2 reader anywhere: `grep -rnE 'flags_v2|config_version|rule_id|variant_key' lib/ --include=*.rb` matches nothing (the one `early_exit` hit at `feature_flags.rb:2103` is the config version 1 condition-loop optimization, not a version 2 field). The preconditions are unmet and consistent with abstaining: this file's Experiment Exposure row is ➖ for the same reason, and the remote evaluation path requests `/flags/?v=2` (`feature_flags.rb:2997`), which is the flags-evaluation `v`, not the definitions-feed one, and is a different parameter on a different endpoint. Scored 🟡 rather than ✅ because the capability is unimplemented, and rather than ❌ because nothing it does contradicts the spec — the same reading [posthog-java.md#n31](posthog-java.md), [posthog-go.md#n24](posthog-go.md) and [posthog-dotnet.md#n28](posthog-dotnet.md) carry.
- **Backwards compatibility:** Backward-compatible. Every part of the capability is additive — a query parameter, a parser over a new field of a response the SDK already reads, and new event properties — and nothing changes for an existing caller until the SDK opts in by sending `v=2`.
- **Remediation:** Treat as a net-new feature, not a defect, and sequence it behind the preconditions the spec names: read `/flags?v=4` records and send `$experiment_exposure` and the config version 2 attribution first. The project timezone this capability needs is the same field [n24](#n24--flag-definition-loader-🟡-partial-downgraded-from--on-2026-12-28) asks the loader to retain, so that fix is a prerequisite rather than separate work. Until then, keep sending no `v` parameter on the definitions request — that is the conforming state. posthog-node is the matrix's one worked ✅ for this capability.
