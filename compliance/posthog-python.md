# posthog-python — SDK Compliance

**Repo:** [PostHog/posthog-python](https://github.com/PostHog/posthog-python)
**Audited commit:** release tag `posthog-v8.17.0` at `a9d7ff3e64640bc5712b7dd84bf959b9bfdc14b1` ([tag](https://github.com/PostHog/posthog-python/releases/tag/posthog-v8.17.0)) — re-audited on 2026-12-14 as a targeted delta from `52d3076e` (8.4.1, 2026-11-30; see [8.17.0 re-audit](#8170-re-audit-2026-12-14)); before that 2026-11-02 at `dca22075`
**Audited against sdk-specs commit:** `4ea3d51`; previously `6c979c7`
**Summary:** 18 ✅ · 18 🟡 · 5 ❌ · 31 ➖ · 0 ❓ (72 rows; 17/18/5/31/0 on 71 rows at `52d3076e`)

**2026-12-01 spec change, not re-audited:** `capture` now has **Events omit the properties PostHog does not store** (change `stop-sending-dropped-event-properties`), whose note says when SDK releases ship. This SDK must stop adding `$active_feature_flags` (`posthog/client.py:2637`, `posthog/feature_flag_evaluations.py:330` at `3609ae363`) and `$feature_flag_payload` on `$feature_flag_called` (`posthog/client.py:5530`, `posthog/feature_flag_evaluations.py:448`).

## 8.17.0 re-audit (2026-12-14)

**Why this run:** rotation priority 1. Two spec changes merged since the previous weekly run bind a
server SDK and name posthog-python directly:
[#309](https://github.com/PostHog/sdk-specs/pull/309) adds "Server SDKs flush queued events when the
process exits on its own" to `flush` and cites python's `atexit` as a conforming implementation, and
[#302](https://github.com/PostHog/sdk-specs/pull/302) moved Flag Rules V2 Local Evaluation to
contract 13.0.0 — the row python owes, and the one the previous run flagged python as the likeliest
first adopter of. It was also the staleness pick among the server SDKs.

**Scope — a targeted re-audit.** The repo advanced from `52d3076e` (8.4.1) to `a9d7ff3e` (8.17.0).
This run scored:

- the **one row new to the matrix**: Flag Rules V2 Local Evaluation ([n26](#n26)) — the first
  non-➖ score for that contract anywhere in the matrix;
- every row the spec delta lands on: Flush ([n6](#n6));
- the rows whose code moved in that range and that carried an open finding: Experiment Exposure
  ([n25](#n25)), whose local-evaluation gap the config version 2 evaluator closes.

Rows outside that set carry forward from 8.4.1 and say so.

| Contract | 8.4.1 | 8.17.0 | Why |
|---|---|---|---|
| Flag Rules V2 Local Evaluation | — | 🟡 | **new row, and the matrix's first real score for it**: the evaluator, the closed parser and the `v=2` feed all ship; dates are read in the project's timezone, which the merged spec does not yet allow ([n26](#n26)) |
| Experiment Exposure | 🟡 | ✅ | A locally evaluated config version 2 read now produces a full record, so it sends `$experiment_exposure` with `locally_evaluated: true` ([n25](#n25)) |
| Flush | 🟡 | 🟡 | The natural-exit flush of #309 conforms on every rule; the pre-existing drop-on-exhaustion gap is untouched ([n6](#n6)) |

posthog-python moves from 17/18/5/31 on 71 rows to **18/18/5/31** on 72 rows (24%→25%; on the
applicable basis, 18 Pass / 41 applicable = 44%).

**posthog-python is the first SDK in this matrix to implement local evaluation of config version 2
flags.** posthog-dotnet and posthog-go were both scored 🟡 on the same contract for abstaining — not
requesting `v=2`, which the spec permits. python requests it and evaluates, which makes it the
reference the other server SDKs can now be read against, and makes its one divergence
([n26](#n26)) worth a spec decision rather than an SDK fix.

**Previous audits:** 2026-11-02 at `dca22075` (68 rows, 17 ✅ · 16 🟡 · 5 ❌ · 30 ➖ · 0 ❓); 2026-10-12 at `509c8525` (64 rows, 13 ✅ · 16 🟡 · 5 ❌ · 30 ➖ · 0 ❓).

**Scope of the 2026-11-30 run — a targeted re-audit.** The repo advanced from `dca22075` to
`52d3076e` (8.1.x → 8.4.1) and sdk-specs advanced to `6c979c7`. This run derived the **three rows new
to the matrix** — Experiment Exposure, Get Remote Config Payload and Session Replay Trigger Groups,
which take the file from 68 to the full 71 — and re-scored every row this cycle's spec delta lands
on: the three AI capabilities (`support-project-secret-keys-for-evaluations`,
`add-experiment-scorers`), MCP Analytics (four `mcp-analytics` changes), Local Feature Flag Evaluator
(four `local-feature-flag-evaluator` changes) and Evaluate Flags. Rows outside that set carry forward
from 2026-11-02 and say so.

**posthog-python is now at the full contract list, and it keeps all four ✅ rows the AI and Emails
capabilities gave it.** The three AI rows were re-derived rather than assumed: the project-secret-key
change and the whole experiment-scorer surface are implemented (see [n22]–[n24]).

**Scope of this run — targeted re-audit.** The repo advanced from `509c8525` to `dca22075` (+19,800
lines across `posthog/`, excluding tests), and sdk-specs advanced from `513d94c` to `be25182` (20
commits touching `openspec/specs/`). This run re-derived: (a) the **four new contracts** the spec
surface gained — Emails, AI Datasets, AI Scorers, Offline Evaluations, all server-scope, and all four
naming posthog-python as a reference implementation; (b) every row the spec delta lands on
(HTTP Client/#81, Retry Queue/#132, Shutdown/#135, Capture Exception/#124, Flag Definition Loader/#88,
Get Feature Flag family/#109, Evaluate Flags/#111, MCP Analytics/#141 #142 #150 #157); and (c) every
pre-existing ❌ and 🟡 row. Rows not in those three sets carry forward from 2026-10-12 and are marked
as such here rather than silently restated as fresh evidence. Note ids are stable across audits: a gap
in the sequence means a note was withdrawn when its row became ✅.

**Headline: posthog-python is the only SDK in this matrix that passes all four new contracts.** The
`emails` and `ai.evaluations` surfaces are the reference implementations the specs were written from,
and each was checked against the spec rather than assumed — see [n21]–[n24] for what was verified.

| # | Contract | Status | Note |
|---|----------|--------|------|
| 1 | Logs | ❌ | [n1] |
| 2 | Traces | ✅ | |
| 3 | Tracing Headers | 🟡 | [n3] |
| 4 | Alias | ✅ | |
| 5 | Capture | 🟡 | [n4] |
| 6 | Capture AI | ✅ | |
| 7 | Capture Exception | ✅ | |
| 8 | Create Person Profile | ➖ | client-side identity/profile-control API (`Applicability: client`); acceptance file `create-person-profile.feature` is `@client`-only |
| 9 | Debug | ➖ | client-side runtime toggle (`Applicability: client`); acceptance file is `@client`-only |
| 10 | Exception Steps | ➖ | spec explicitly scopes single-user buffer to client SDKs; server/multi-tenant explicitly out of scope pending a follow-up spec |
| 11 | Flush | 🟡 | [n6]; the new natural-exit requirement ([#309](https://github.com/PostHog/sdk-specs/pull/309)) is met in full, the drop-on-exhaustion gap stands |
| 12 | Get Anonymous ID | ➖ | client-side ambient-identity getter (`Applicability: client`); acceptance file is `@client`-only |
| 13 | Get Distinct ID | 🟡 | [n7] |
| 14 | Get Feature Flag | ✅ | |
| 15 | Get Feature Flag Payload | 🟡 | [n8] |
| 16 | Get Feature Flag Result | ✅ | |
| 17 | Get Feature Flags | ✅ | |
| 18 | Get Feature Flags And Payloads | ✅ | |
| 19 | Evaluate Flags | 🟡 | [n17] |
| 20 | Get Session ID | ➖ | client-side session-manager read (`Applicability: client`); acceptance file is `@client`-only |
| 21 | Group | ➖ | client-side ambient-context setter (`Applicability: client`); server SDKs use `group_identify` directly instead; `contexts.py`'s otherwise-fairly-complete context model has no group field |
| 22 | Group Identify | ✅ | |
| 23 | Identify | ✅ | spec explicitly documents "Python — no `identify()` method" as the canonical Python shape (`set()`/`set_once()` + manual `capture('$identify', ...)`); new anon-id-transition scenario is tagged `@client`-only, confirmed no server-relevant change |
| 24 | Is Feature Enabled | 🟡 | [n9] |
| 25 | Is Opt Out | ➖ | client-side persisted consent-state getter (`Applicability: client`); acceptance file is `@client`-only |
| 26 | Is Session Replay Active | ➖ | client-side session-replay status getter (`Applicability: client`); acceptance file is `@client`-only |
| 27 | On Feature Flags | ➖ | client-side callback/event surface tied to ambient flag state (`Applicability: client`); acceptance file is `@client`-only |
| 28 | Opt In | ➖ | client-side persistent consent toggle (`Applicability: client`); acceptance file is `@client`-only |
| 29 | Register | ➖ | client-side persistent super-properties registry (`Applicability: client`); acceptance file is `@client`-only |
| 30 | Reload Feature Flags | ➖ | client-side ambient flag-cache refresh primitive (`Applicability: client`); acceptance file is `@client`-only |
| 31 | Reset | ➖ | client-side ambient-identity/session/super-properties clear (`Applicability: client`); acceptance file is `@client`-only with no `@server`/`@both` scenarios; new bootstrap-options extension is a browser-only `MAY` and not yet even mirrored into the `.feature` file |
| 32 | Reset Group Properties For Flags | ❌ | [n10] |
| 33 | Reset Person Properties For Flags | ❌ | [n10] |
| 34 | Screen | ➖ | client-side screen-view capture primitive (`Applicability: client`); no `screen()` symbol exists at all, matching the spec's own carve-out |
| 35 | Set Group Properties For Flags | ❌ | [n10] |
| 36 | Set Person Properties | ➖ | client-side ambient-identity property setter (`Applicability: client`); Python expresses the equivalent via `set()`/`set_once()` (separate events); acceptance file stayed `@client`-only (unlike its four `*_for_flags` siblings) |
| 37 | Set Person Properties For Flags | ❌ | [n10] |
| 38 | Setup | ✅ | |
| 39 | Shutdown | 🟡 | [n11] |
| 40 | Start Session Recording | ➖ | client-side session-replay control (`Applicability: client`); acceptance file is `@client`-only |
| 41 | Stop Session Recording | ➖ | client-side session-replay control (`Applicability: client`); acceptance file is `@client`-only |
| 42 | Unregister | ➖ | client-side persistent super-properties registry (`Applicability: client`); acceptance file is `@client`-only |
| 43 | Application Lifecycle | ➖ | mobile/native app install/foreground/background lifecycle; spec excludes server SDKs explicitly, acceptance is `@client`-only |
| 44 | Autocapture | ➖ | browser/mobile UI-event auto-capture; spec excludes server SDKs explicitly (no UI event stream), acceptance is `@client`-only |
| 45 | Before Send Hook | 🟡 | [n12] |
| 46 | Consent Gating | ➖ | client-side persistent per-user consent gate (`Applicability: client`); acceptance is `@client`-only; Python's `disabled` kill switch is a distinct, coarser mechanism |
| 47 | Device ID Generator | ➖ | client-side persisted anonymous/device-id bootstrap (`Applicability: client`); acceptance is `@client`-only |
| 48 | Event Batcher | 🟡 | [n13] |
| 49 | Exception Event Metadata | 🟡 | [n14] |
| 50 | Feature Flag Cache | 🟡 | [n15] |
| 51 | Feature Flag Called Tracker | ✅ | |
| 52 | Flag Definition Loader | ✅ | |
| 53 | Flag Rules V2 Local Evaluation | 🟡 | [n27] |
| 54 | HTTP Client | 🟡 | [n18] |
| 55 | Local Feature Flag Evaluator | 🟡 | [n19] |
| 56 | Persistent Storage | ➖ | client-side persistent state layer (ambient identity/cached SDK state) (`Applicability: client`); acceptance is `@client`-only; Python has no local disk persistence |
| 57 | Remote Config | ➖ | client-side ambient project-config bootstrap (session replay/surveys/flags config) (`Applicability: client`); Python's `get_remote_config_payload()` is a narrow, unrelated per-flag encrypted-payload fetch |
| 58 | Retry Queue | 🟡 | [n16] |
| 59 | Session Manager | ➖ | client-side ambient session id/rotation/persistence (`Applicability: client`); acceptance is `@client`-only |
| 60 | Session Replay Ingestion Controls | ➖ | browser/mobile session-replay sampling/trigger controls (`Applicability: client`); acceptance is `@client`-only |
| 61 | Session Replay Privacy | ➖ | browser/mobile DOM/screenshot masking (`Applicability: client`); acceptance is `@client`-only |
| 62 | Surveys | ➖ | browser/mobile survey display lifecycle (`Applicability: client`); acceptance is `@client`-only, including the new intro-screen scenarios; Python has zero survey-related code at all |
| 63 | Bootstrap | ➖ | client-side cold-start flag/identity hydration from server-rendered values (`Applicability: client`); acceptance file (`bootstrap.feature`) is `@client`-only; no local-storage/cold-start problem exists server-side |
| 64 | Session Replay Debug Properties | ➖ | `client` applicability; the spec states server SDKs observe no session timeline and attach none of these keys; Python has no replay subsystem |
| 65 | MCP Analytics | 🟡 | [n20] |
| 66 | Emails | ✅ | [n21] |
| 67 | AI Datasets | ✅ | [n22] |
| 68 | AI Scorers | ✅ | [n23] |
| 69 | Offline Evaluations | ✅ | [n24] |
| 70 | Experiment Exposure | ✅ | was 🟡; 8.17.0 evaluates config version 2 flags locally and sends the exposure with `locally_evaluated: true` — [n25] |
| 71 | Get Remote Config Payload | 🟡 | [n26] |
| 72 | Session Replay Trigger Groups | ➖ | new capability this cycle ([#241](https://github.com/PostHog/sdk-specs/pull/241)). `Applicability: client` — "browser and UI/mobile SDKs that own session replay capture. Server SDKs are out of scope" (`openspec/specs/session-replay-trigger-groups/spec.md:11`). Python has no replay subsystem and reads no `sessionRecording` config |

## Notes

### n1 — Logs (❌ Fail)
- **Spec requires:** A `captureLog`/logger API that produces OTLP-shaped log records and ships them via `POST {host}/i/v1/logs`, with severity-number mapping, batching/rate-capping, gzip, and retry/413 handling.
- **SDK currently:** No implementation at all. `grep` for `captureLog`, `i/v1/logs`, `logRecord`, `severityNumber` across the repo returns zero matches. `posthog/_logging.py` is exclusively stdlib `logging`-based internal SDK diagnostics (prefixes messages with `"[PostHog]"`) — unrelated to the product Logs capability. `posthog/metrics_capture.py` implements a separate, unrelated OTLP *metrics* pipeline (ships to `/i/v1/metrics`, statsd-style `count`/`gauge`/`histogram`), with no `body`/`severityNumber`/log-record concept. No `logs`/`traces` acceptance feature file exists yet (`acceptance/public|private/logs.feature` doesn't exist), so there are no scenario tags to cross-check either.
- **Backwards compatibility:** Backward-compatible — this is a net-new, purely additive subsystem; nothing existing needs to change or be removed.
- **Remediation:** Implement a `capture_log`/`Logger` surface mirroring the client SDKs' OTLP-log shape, wired to a new `/i/v1/logs` transport, with its own batching/rate-cap policy.

### n2 — Traces (withdrawn — row is now ✅)
Withdrawn this run. posthog-python shipped a dependency-free tracing subsystem since the last audit
(`posthog/tracing/`): a public `start_span`/`with_span` surface (`span.py`, `__init__.py`), OTLP
encoding without any `opentelemetry` import (`grep -rn 'from opentelemetry' posthog/tracing` → zero
matches), W3C `traceparent`/`tracestate` interop with bounded header handling (`_traceparent.py`), a
span queue with the spec's knobs at the spec's defaults (`_config.py`: flush interval 5 s, export
batch 512, queue 2048, 128 attributes/events per span, 8192-char attribute values, 10,000 live spans,
3600 s max span age, `before_span_send`), gzip and a 10 MiB local body bound, and retry classification
matching the spec exactly (`_transport.py:148-159`: 2xx ok, 413 shrink, `>=500` plus 408/429 retry with
a parsed `Retry-After` floor, every other status fatal). The old finding — that the only OTel-shaped
code was the `posthog/ai/otel` bridge to `/i/v0/ai/otel`, which the spec explicitly excludes — no longer
describes the SDK. That bridge still exists and is still out of scope; it is no longer the only thing
there.

### n3 — Tracing Headers (🟡 Partial)
- **Spec requires:** `both` applicability. Server-side responsibilities: request-scoped middleware extracting `X-POSTHOG-DISTINCT-ID`/`X-POSTHOG-SESSION-ID` (case-insensitively) into context; sanitize (trim/strip control chars/cap length); explicit call-site values take precedence over context; personless-capture fallback (random `distinct_id` + `$process_person_profile=false`) when no identity is resolvable; flag-evaluation APIs should no-op/return-empty (no network call, no `$feature_flag_called`) when no identity is resolvable anywhere; per-request isolation; headers never used for auth. Acceptance file `acceptance/private/tracing-headers.feature` has 2 `@client` and 5 `@server` scenarios.
- **SDK currently:** `posthog/contexts.py` implements genuine `contextvars.ContextVar`-based per-task isolation with fork-safety (`os.register_at_fork`). `posthog/integrations/django.py` implements real middleware with header extraction, sanitization (`_sanitize_tracing_header_value`: strips C0/C1 control chars via regex, trims whitespace, caps at `_MAX_TRACING_HEADER_LENGTH = 1000`), and sync+ASGI-async support; `posthog/integrations/celery.py` propagates the same headers producer→worker (as Celery message headers, not HTTP). Personless fallback matches spec exactly (`get_identity_state()` falls back to context, else generates a random id and sets `$process_person_profile=False`). **Improved since last audit:** `Client.evaluate_flags()` (`client.py` ~4013-4085) now falls back to `get_context_distinct_id()` when `distinct_id` is omitted, and returns an *empty* `FeatureFlagEvaluations` snapshot (no `/flags` request, no `$feature_flag_called`) when no identity is resolvable anywhere — directly satisfying the spec's flag-evaluation-without-identity requirement, closing a gap the previous audit had flagged. Remaining gaps: (1) the legacy, still-widely-used `get_feature_flag()`/`get_all_flags()`/`feature_enabled()` still require `distinct_id` as a mandatory positional argument with no context-fallback and no empty/no-op path; (2) only Django and Celery have first-class integrations — no Flask/FastAPI-specific middleware exists (a `playgrounds/fastapi-exception-capture/app.py` demo calls `capture_exception` manually with an explicit `distinct_id`, it does not use `contexts.new_context()`/header extraction, so it's an example, not an integration).
- **Backwards compatibility:** Backward-compatible — adding an optional context-fallback default for `distinct_id` on the legacy flag APIs, and adding Flask/FastAPI middleware, are both purely additive.
- **Remediation:** Make `distinct_id` optional (falling back to `contexts.py`'s ambient value, else no-op) on `feature_enabled`/`get_feature_flag`/`get_all_flags`; add Flask/FastAPI middleware modules alongside the existing Django/Celery ones.

**Re-verified 2026-11-02 at `dca22075` — one of the two gaps is closed.** Gap (2) is withdrawn:
`posthog/integrations/` now carries `flask.py`, `asgi.py` and `drf.py` alongside `django.py` and
`celery.py`, all sharing a new `posthog/integrations/_tracing_headers.py` that holds
`_sanitize_tracing_header_value()` and `_read_tracing_header(..., "X-POSTHOG-DISTINCT-ID")`, so header
extraction and sanitization are no longer Django-only. Gap (1) **stands**: `Client.get_feature_flag`
(`client.py:4295-4298`), `feature_enabled` (`:3976-3979`) and `get_all_flags` still take `distinct_id`
as a mandatory positional argument with no context fallback and no empty/no-op path, unlike
`evaluate_flags()`. The row stays 🟡 on that one remaining gap.

### n4 — Capture (🟡 Partial)
- **Spec requires:** `both` applicability. Enrich events with `distinct_id`/timestamp/uuid/`$lib`+`$lib_version`/super-properties/`$groups`; honor an opt-out state so that capture is dropped silently with no network call (acceptance scenario "Capture honors opt-out state" is tagged `@both`); support a `before_send` hook that can mutate/drop events. Two requirements are new since the last audit: **Environment-sourced release identifier** (`POSTHOG_RELEASE_ID` read once at construction, trimmed, blank-as-unset, stamped on the shared event path before `before_send`, explicit/super/context values win, kept out of `$set`/`$set_once`/`$group_set`, **and retained on a minimized `$feature_flag_called` event**) and **Caller-supplied event properties take precedence**, whose server paragraph explicitly records python's `super_properties`-after-caller order as conformant.
- **SDK currently:** The two new requirements are almost entirely met. `posthog/release_id.py::_resolve_release_id()` reads `POSTHOG_RELEASE_ID` once, trims it and maps blank to `None`; `client.py:969` / `async_client.py:152` resolve it at construction; `client.py:2436-2439` stamps it in the shared `_enqueue()` with `setdefault`, after the `super_properties` merge and before `before_send` — so caller, super-property and context values win, every shared-path event type (`$exception`, `$create_alias`, `$groupidentify`, `$set`) carries it, and a hook can delete it. **The one gap is the minimized flag-called event:** `$release_id` is not in `_MINIMAL_FLAG_CALLED_EVENT_PROPERTIES` (`client.py:309-341`), and the allowlist filter at `client.py:2449-2452` runs *after* the release-id stamp, so a minimized `$feature_flag_called` strips the property the capture spec says it SHALL retain. The merge-order requirement is satisfied as written for a server SDK. Unchanged from the last audit: `grep -rn "opt_out\|opt_in\|is_opted_out" posthog/client.py posthog/__init__.py` → zero matches; there is still no dynamic runtime opt-out API, only the constructor-time `disabled` kill switch.
- **Backwards compatibility:** Backward-compatible — adding `$release_id` to the allowlist frozenset is a one-line additive change, and adding `opt_in()`/`opt_out()`/`is_opted_out()` methods is purely additive.
- **Remediation:** Add `"$release_id"` to `_MINIMAL_FLAG_CALLED_EVENT_PROPERTIES` (it is a static, low-cardinality runtime identity property, exactly the category the allowlist already keeps `$lib`/`$os` for); separately, add a dynamic `opt_out_capturing()`/`opt_in_capturing()`/`is_opted_out()` API distinct from the static `disabled` switch.

**Re-verified 2026-11-02 at `dca22075` — unchanged.** `$release_id` is still absent from
`_MINIMAL_FLAG_CALLED_EVENT_PROPERTIES` (`client.py:318-349`, the frozenset now ends at
`$python_version`), while the stamp still runs at `client.py:2594-2597` ahead of the allowlist filter,
so a minimized `$feature_flag_called` still strips it. `grep -rn "opt_out\|opt_in\|is_opted_out"
posthog/client.py posthog/__init__.py` still returns zero matches. #143 ("one property precedence for
client SDKs") narrowed the precedence requirement to client SDKs and does not change this row;
#127 (client-side rate-limiter clock bound) is likewise client-scoped.

### n5 — Capture Exception (withdrawn — row is now ✅)
Withdrawn this run on new spec text, not new code. The previous note's sole finding was that
posthog-python emits no flat top-level `$exception_type`/`$exception_message` (removed deliberately in
7.3.1 and never re-added), contradicting the then-current acceptance scenario. sdk-specs PR
[#103](https://github.com/PostHog/sdk-specs/pull/103) reversed that requirement: the capture-exception
spec now states that "the canonical exception type and message … SHALL be represented by the primary
exception entry at `$exception_list[0].type` and `$exception_list[0].value`" and that the legacy flat
properties "are not required for standard capture paths", and the scenario's flat-property assertions
were deleted. The SDK's existing behavior — ordered `$exception_list`, ordered frames, ascending source
context, preserved tracebacks, no flat duplicates — is exactly what the spec now asks for. The wire-format
questions around `mechanism`, `$exception_source` and reserved-key precedence remain tracked under [n14].

### n6 — Flush (🟡 Partial)
- **Spec requires:** `@both`. No-op on empty queue with no network call; bypass `flush_at`/`flush_interval` and drain immediately; on delivery failure (e.g. 503) must not throw, and the failed event must remain queued for a later retry.
- **SDK currently:** `Client.flush(timeout_seconds=10)` (`posthog/client.py:2426`) delegates to per-lane blocking on `queue.unfinished_tasks`, correctly no-ops on an empty queue and bypasses batching intervals, and is wrapped so it never throws — matching the spec on those points. But `Consumer.upload()` (`consumer.py:167-193`) unconditionally calls `queue.task_done()` in a `finally` block regardless of send success, and once `is_retryable()`'s retry budget (`consumer.py:310-322`) is exhausted, `upload()` catches/logs/calls `on_error` — the batch is **not re-enqueued**, it is permanently dropped. `flush()` itself doesn't throw (matches spec), but failed events are not retained for retry as required; the SDK's own `join()`/`shutdown()` docstrings explicitly acknowledge "Failed or undrainable events may be dropped."
- **8.17.0 (`a9d7ff3e`), scored this run: the new natural-exit requirement passes; the row stays 🟡
  on the gap above, which this run did not re-read.** "Server SDKs flush queued events when the
  process exits on its own" ([#309](https://github.com/PostHog/sdk-specs/pull/309),
  `flush/spec.md:160`) is a SHOULD with four SHALLs for an SDK that takes it up. The spec cites
  python's `atexit` as a conforming implementation; verified at the tag:
  - **Bounded, one deadline across every queue and every client.** `_get_atexit_deadline()` computes
    `time.monotonic() + _ATEXIT_FLUSH_TIMEOUT_SECONDS` (1.0 s) once, in a module-level global under
    its own lock (`posthog/client.py:216`, `:363-368`), so the deadline is shared across live
    clients rather than added up. `_atexit` drives the event lanes, the span flush and the metrics
    flush against that one deadline (`:4338-4352`).
  - **Doesn't hold the process open.** Each wait is `max(0.0, deadline - time.monotonic())`, and the
    `finally` arm calls `consumer.pause()` on every consumer — "a non-draining stop … do not join
    in-flight requests at exit" (`:4353-4358`). Consumers are daemon threads, so nothing survives
    the deadline.
  - **Tearing the client down is allowed here.** The rule reserves the "keep working" requirement
    for a hook the process can continue past, such as Node's `beforeExit`; `atexit` is final, so
    pausing workers is the permitted branch.
  - **Never fails the app.** The handler is wrapped in `@no_throw()` (as are `_atexit_spans` and
    `_atexit_metrics_autocapture`, `:4364`, `:4370`) and takes no part in the exit status. The
    reentrancy guard at `:4331-4336` returns when a daemon lifecycle worker already owns cleanup,
    so an explicit `shutdown()` racing the hook does not double-flush.
  - The "no hook in an edge runtime" rule does not arise: there is no edge build of this SDK.
- **Backwards compatibility:** Breaking — re-enqueueing failed batches changes delivery/ordering semantics (duplicate-send risk, unbounded queue growth under sustained outage) that the current design deliberately avoids. Any fix should be opt-in rather than a silent default-behavior change.
- **Remediation:** Add an opt-in "retain failed batches for next flush cycle" mode, clearly documented as changing delivery-ordering guarantees; keep drop-on-exhaustion as the default to avoid surprising existing integrations.

### n7 — Get Distinct ID (🟡 Partial)
- **Spec requires:** Spec's own `## Applicability` says `client`, but the acceptance feature `get-distinct-id.feature` is tagged `@both` at the feature level and contains an explicit `@server` scenario: "Server SDKs do not expose ambient distinct id state" — `WHEN get distinct id is called on a server SDK THEN the SDK should report that no ambient distinct id is available.` This models a defined, satisfiable server contract: server SDKs are expected to expose *some* callable answering this question, even if the answer is "no ambient id available."
- **SDK currently:** No `get_distinct_id()` method exists on `Client` or at module level (`posthog/__init__.py`) at all — confirmed via `grep -rn "def get_distinct_id" posthog/*.py` (zero matches). `contexts.py`'s internal helpers (e.g. `get_context_distinct_id()`) only read an explicitly-set `contextvars` value inside a `with new_context()` block for internal event-enrichment use, and are not a general-purpose, always-callable public API answering the acceptance scenario's question. There is no public symbol a caller can invoke to get the "no ambient id available" answer the scenario expects.
- **Backwards compatibility:** Backward-compatible — adding a `get_distinct_id()` that returns `None` (or a documented sentinel) outside of an active context, and returns the context's id inside one, is purely additive.
- **Remediation:** Add a public `Client.get_distinct_id()` / module-level `posthog.get_distinct_id()` that returns the current context's distinct id if set, else `None`, satisfying the `@server` scenario explicitly.

### n8 — Get Feature Flag Payload (🟡 Partial)
- **Spec requires:** `get_feature_flag_payload(key, distinct_id, ...)` evaluated standalone (independent of any prior `get_feature_flag` call), suppressing `$feature_flag_called` by default (`send_feature_flag_events=False`), returning `None` on a missing flag without raising.
- **SDK currently:** `Client.get_feature_flag_payload` (`posthog/client.py:3582-3595`) correctly defaults `send_feature_flag_events=False`. But the **module-level** free function `posthog.get_feature_flag_payload` (`posthog/__init__.py:936-947`) still defaults `send_feature_flag_events=True` (line 944), contradicting the `Client` method's spec-correct default — top-level callers (the SDK's most common usage pattern, `import posthog; posthog.get_feature_flag_payload(...)`) get unwanted `$feature_flag_called` events by default.
- **Backwards compatibility:** Backward-compatible — flipping the `__init__.py` module-level default from `True` to `False` only reduces unwanted analytics events; no signature change. Worth a changelog callout since it changes a default side effect for existing callers relying on the current default.
- **Remediation:** Change `posthog/__init__.py`'s `get_feature_flag_payload` default `send_feature_flag_events` to `False`, matching `Client.get_feature_flag_payload`.

### n9 — Is Feature Enabled (🟡 Partial, upgraded from ❌)
- **Spec requires:** `both`. The SDK SHALL accept a caller-supplied boolean default and return it whenever the flag has no value (missing key, not loaded, failed request); a flag with any value (including `False`/variant) always wins over the default.
- **SDK currently:** The legacy, primary-surface `Client.feature_enabled` (`posthog/client.py:3171-3235`) still has **no `default_value` parameter at all** — signature is `feature_enabled(key, distinct_id, *, groups, person_properties, group_properties, only_evaluate_locally, send_feature_flag_events=True, disable_geoip, device_id)` — and unconditionally returns `None` on a missing/failed flag, with no way for a caller to make it resolve to `True`/`False` on a miss. It is now marked with a `DeprecationWarning` pointing at the newer API. Its designated successor, `Client.evaluate_flags(...).is_enabled(key, default_value=False)` (`posthog/feature_flag_evaluations.py:93-109`), **does** accept and correctly honor a caller-supplied `default_value`, confirmed by `test_is_enabled_prefers_flag_value_over_default_value` — fully satisfying this spec's requirement, just via the newer two-step call shape rather than the single legacy method. Since a fully compliant, non-deprecated path exists on the same SDK, this is upgraded from the previous ❌ to 🟡 (primary/most-discoverable legacy method still non-compliant; successor is compliant).
- **Backwards compatibility:** Backward-compatible — adding `default_value` to `feature_enabled()` is a purely additive optional parameter, though arguably low-priority given the method is being sunset in favor of `evaluate_flags()`.
- **Remediation:** Either add `default_value: bool = False` to legacy `feature_enabled()` for parity, or explicitly document `evaluate_flags(...).is_enabled(default_value=...)` as the spec-compliant replacement and steer callers there.

### n10 — Set/Reset Person/Group Properties For Flags (❌ Fail, all four contracts)
- **Spec requires:** Each of these four specs' own `## Applicability` line says `client` ("Server SDKs usually take person/group properties directly on each flag-evaluation call instead of maintaining a persistent local override store"). However, all four acceptance feature files (`set-person-properties-for-flags.feature`, `set-group-properties-for-flags.feature`, `reset-person-properties-for-flags.feature`, `reset-group-properties-for-flags.feature`) are tagged `@both` at the feature level *and* on every individual scenario (re-confirmed by direct read), with concrete, generically-written scenarios that make no client-only assumption and are mechanically satisfiable server-side. Per this audit's acceptance-precedence convention, these are treated as in-scope-but-unimplemented rather than N/A. (By contrast, the sibling `Set Person Properties` contract's acceptance file stayed `@client`-only with no override, so it correctly remains ➖.)
- **SDK currently:** `grep -rn "person_properties_for_flags\|group_properties_for_flags\|properties_for_flags"` across the entire repo returns zero matches for all four. `person_properties`/`group_properties` exist only as per-call kwargs on `get_feature_flag`/`get_all_flags`/`evaluate_flags`, never persisted between calls; `feature_flag_evaluations.py`'s `FeatureFlagEvaluations` is an immutable per-call snapshot, not a mutable persistent override cache; `contexts.py` (542 lines, read in full) has no property-override-store pattern either. `group_identify()` emits a `$groupidentify` **event** to update the group profile server-side but is not a local override cache consulted by subsequent flag-evaluation calls, so it doesn't satisfy these contracts. No `reset_*_properties_for_flags()`/`set_*_properties_for_flags()` methods exist anywhere.
- **Backwards compatibility:** Backward-compatible — a new opt-in stateful override cache (e.g. scoped to `contexts.py`'s per-request/task context, mirroring the existing `contextvars`-based session/distinct-id pattern) would be purely additive; no existing call signature needs to change.
- **Remediation:** Add `set_person_properties_for_flags()`/`set_group_properties_for_flags()`/`reset_person_properties_for_flags()`/`reset_group_properties_for_flags()` on `Client`, backed by a context-scoped override store consulted by the flag-evaluation call sites as a default merged with (and overridable by) explicit per-call `person_properties`/`group_properties`. Also worth flagging upstream to sdk-specs maintainers: the spec-prose `Applicability: client` and the acceptance files' `@both` tags are inconsistent and should be reconciled.

### n11 — Shutdown (🟡 Partial)
- **Spec requires:** `@both`. Flush pending events, stop workers permanently, reject/no-op future captures, be idempotent, and not crash on delivery failure (record a delivery warning instead). Error Handling section now says Promise-based SDKs SHOULD *resolve* (not reject) on shutdown-timeout, logging a critical diagnostic instead — this clause explicitly scopes to "Promise-based SDKs."
- **SDK currently:** `Client.shutdown()` (`posthog/client.py:2766`, fully synchronous/void, no `timeoutMs`/Promise return type — the Promise-timeout-resolve clause is confirmed N/A for Python, matching the spec's own "Surface Variants" table listing `Python: shutdown(): void`) delegates to lifecycle helpers that: close every lane then drain queues (`_shutdown_once`), join consumer threads and stop the feature-flag poller / flag-definition cache provider (`_join_once`), explicitly clear the feature-flag-called dedupe tracker (`self.distinct_ids_feature_flags_reported.clear()`), and check `self._shutdown_complete` for idempotency (tested extensively, including join/shutdown race conditions, in `test_client.py`). `_Lane.enqueue()` checks `self._closed` and drops-with-log any event received after shutdown. `Consumer.upload()` never propagates delivery-failure exceptions (logs + optional `on_error`, always calls `queue.task_done()`), and the whole `shutdown()` method is wrapped so it cannot throw. One remaining deviation: calling `shutdown()` from within an `on_error`/lifecycle-callback context is deferred to a background daemon thread (`_defer_lifecycle_from_callback`) rather than blocking synchronously — an intentional, documented anti-deadlock measure for that narrow reentrant case, not a spec violation (the spec doesn't test or forbid this), but a real, worth-flagging deviation from naive synchronous-shutdown expectations.
- **Backwards compatibility:** Needs deprecation path — the callback-deferral behavior is intentional (avoids a deadlock) and shouldn't silently change; document it as a known, accepted deviation rather than "fixing" it away, since doing so risks reintroducing the deadlock it was designed to prevent.
- **Remediation:** Document the callback-deferral edge case explicitly in the public API docs as an accepted platform-specific variation; no code change recommended given the deadlock risk. (Downgraded from being the sole open item — all other Shutdown requirements are confirmed compliant on re-verification.)

**Re-verified 2026-11-02 at `dca22075` — new spec text, verdict unchanged.** sdk-specs
[#135](https://github.com/PostHog/sdk-specs/pull/135) added "Shutdown stops work when its timeout
elapses", whose rules are conditioned on "Where `shutdown` takes or defaults to a timeout".
`Client.shutdown()` (`client.py:3360`) still takes no timeout and its own docstring states "Event
draining has no timeout", so the requirement's precondition is not met for the event drain — only the
trace drain has a budget (two 30-second windows). The requirement's two acceptance scenarios are
tagged `@both` and call `shutdown` *with* a timeout, which this SDK cannot express. **This needs a
human reading:** either the spec's conditional phrasing makes the scenarios inapplicable to a
no-timeout surface, or the `@both` tag makes a timeout parameter mandatory for server SDKs. The row
stays 🟡 on the pre-existing finding rather than being downgraded on an ambiguity.

### n12 — Before Send Hook (🟡 Partial)
- **Spec requires:** `both` applicability, acceptance `@both`. A `beforeSend(event) -> event | null` hook run after event assembly and before enqueue; can mutate or drop (`null`/`None` return); spec explicitly frames multi-hook chaining as an optional capability ("Some SDKs allow multiple hooks... Support hook chaining **when configured as an array**"), stopping the chain on drop; hook exceptions must not crash the caller.
- **SDK currently:** Single choke point `_enqueue()` (`posthog/client.py`), fed by `capture`, `set`/`set_once`, `group_identify`, `alias`, `capture_exception`, `capture_ai`, and `$feature_flag_called` emission — covers all event types. `before_send` executes after `clean(msg)` and property assembly; returning `None` drops the event (logged); a mutated dict is re-cleaned and used; hook exceptions are caught, logged, and fall back to the original message — confirmed via `posthog/test/test_before_send.py`. Deviation: only a single callable is supported (`_set_before_send()`; `BeforeSendCallback = Callable[[dict], Optional[dict]]`, `types.py`) — no `List[BeforeSendFn]` chaining, so the optional "some SDKs" chaining behavior is unimplemented. None of the acceptance scenarios test chaining, so the acceptance suite itself passes; this is a narrower gap than a hard `SHALL`.
- **Backwards compatibility:** Backward-compatible — widening the parameter type to accept `Union[Callable, List[Callable]]` doesn't break existing single-callable callers.
- **Remediation:** Accept a list of callables in addition to a single callable in `_set_before_send()`, running each in order and stopping the chain on a `None`/drop return.

### n13 — Event Batcher (🟡 Partial)
- **Spec requires:** `both`. Accumulate events; flush at a count threshold (`flushAt`) or on an interval timer (`flushInterval`); cap total batch payload size; preserve FIFO order; explicit flush/shutdown drains immediately; spec notes "some SDKs" shrink the batch and retry on HTTP 413.
- **SDK currently:** Defaults `flush_at=100`, `flush_interval=5.0`s, `max_queue_size=10000`. `Consumer.next()` flushes on count threshold, interval timeout, or the `BATCH_SIZE_LIMIT` (5 MiB) cap; a per-event cap `MAX_MSG_SIZE` (900 KiB, or `AI_MAX_MSG_SIZE` 8 MiB on the AI lane) drops oversized single events before batching. FIFO preserved via stdlib `queue.Queue`. Explicit drain via `flush()`/`shutdown()`. Re-confirmed via `grep -rn "413" posthog/`: `consumer.py::is_retryable()` excludes 413 from the retryable set, and `capture_v1.py`'s `_TERMINAL_STATUSES` explicitly includes 413 as terminal (dropped, not retried/shrunk) — no 413-triggered adaptive batch-size shrink-and-retry exists anywhere in the ingestion path. This is an explicitly optional ("some SDKs") spec item, so this is a minor deviation, not a hard gap.
- **Backwards compatibility:** Backward-compatible — adding 413-triggered shrink-and-retry logic is additive and doesn't change existing behavior for other status codes.
- **Remediation:** Low priority given the spec frames this as optional; if pursued, add a batch-split-and-retry path specifically for HTTP 413 responses.

### n14 — Exception Event Metadata (🟡 Partial, upgraded from ❌)
- **Spec requires:** `both`. Every entry carries a `mechanism`; `handled`/`synthetic` are serialized only when known and MUST NOT be invented; nested entries are linked by `mechanism.exception_id`/`parent_id`/`source` using the canonical `cause`/`context`/`member`/... vocabulary with a 50-entry cap; `$exception_source` comes only from concrete capture-boundary knowledge; `$exception_level` is normalized per the boundary table; and — the requirement that decides this row — **"Application property bags MUST NOT override SDK-owned `$exception_list`, `$exception_level`, `$exception_source`, `$debug_images`, or processor-owned properties"**, with unrecognized reserved keys ignored or replaced by the canonical generated value.
- **SDK currently:** Substantially rebuilt since the last audit, and most of the old ❌ findings are closed. `posthog/exception_utils.py` now threads `exception_id`/`parent_id` through the ordinary chained-exception traversal (`:647-686`, `:771-784`), omits `handled` on nested entries (`:677`) while defaulting the root to `True` (`:681`), keeps an explicit `synthetic` only when it is a real bool (`:592-593`), caps the tree at `_MAX_EXCEPTION_ENTRIES` with cycle detection via `seen_exception_ids` (`:724-737`, `:783-784`), and validates a supplied mechanism against the canonical key set (`:584`). The uncaught paths now say so: `exception_capture.py:92` and `:113` pass `handled: False`. `$exception_level` is normalized on the core path (`client.py:2197`, `_normalize_exception_level`) and `$exception_source` is set from typed capture metadata (`client.py:2204`). **The remaining gap is precedence.** `client.py:2192-2205` builds the SDK-owned properties and then runs `properties.update(caller_properties)`, so an application property bag still overrides `$exception_list`, `$exception_level` and `$exception_source` — exactly what the requirement forbids. The SDK knows: `client.py:2160-2190` computes `reserved_property_overrides` and raises a `DeprecationWarning` naming them ("deprecated and will be removed in the next major version"), suppressing the warning if the host promotes warnings to errors so capture never throws. So the behavior is non-conformant but already on a declared removal path.
- **Backwards compatibility:** Needs deprecation path — the deprecation is already shipped and announced for the next major, which is the right shape. Dropping the override now would silently change behavior for callers relying on it today; the SDK has chosen to warn first.
- **Remediation:** On the next major, stop merging reserved keys from the caller's property bag — ignore them (or route them through the existing typed `capture_metadata` channel, which already participates in precedence correctly) and keep the generated canonical values. No other change is needed for this row.

### n15 — Feature Flag Cache (🟡 Partial)
- **Spec requires:** Spec prose applicability says `client`, but the acceptance file (`acceptance/private/feature-flag-cache.feature`) is tagged `@both` with generic scenarios ("Cache serves reads without a network request," "Cache is cleared on identity reset") that are mechanically applicable server-side too — treated as in-scope per this audit's acceptance-precedence rule (this spec/acceptance-tag mismatch persists unresolved since the last audit). Requires an internal store serving evaluated flag values/payloads from local memory as the *primary* read path (no network call on a cache hit), populated on load, cleared on reset/identity invalidation.
- **SDK currently:** `posthog/utils.py`'s `FlagCache`/`RedisFlagCache` implement a genuine per-`(distinct_id, flag_key)` evaluated-result cache with TTL/version/LRU eviction, written on every evaluation via `set_cached_flag`. Re-confirmed the read path is still **never exercised on the normal/happy path**: `_get_stale_flag_fallback()` is called exclusively from exception handlers (`QuotaLimitError`, timeouts, connection errors, `APIError`, generic `Exception`) inside `_get_feature_flag_result`, so every ordinary call still re-evaluates locally or re-fetches remotely; the cache never short-circuits a normal call the way "serves reads without a network request" requires. There is still no client-side `reset()`-equivalent method (server SDK, stateless per-call), so "cache cleared on identity reset" has no code path to satisfy — though `flag_cache.invalidate_version()` does fire on flag-*definition* changes (a different, narrower invalidation trigger).
- **Backwards compatibility:** Backward-compatible — making `FlagCache` a primary read-path (opt-in, since server SDKs often want per-request freshness) would be additive; no removal needed.
- **Remediation:** Either (a) document that `FlagCache` is intentionally fallback-only (a staleness-tolerance mechanism, not a read-path optimization) and note the spec/acceptance-tag mismatch upstream, or (b) add an opt-in "serve from cache first" mode consulted before remote/local evaluation.

### n16 — Retry Queue (🟡 Partial)
- **Spec requires:** `both`. In-memory/persisted queue with backpressure/drop-when-full; flush on size/timer/explicit trigger; classify retryable (network errors, 5xx, 429, timeouts) vs. non-retryable (most 4xx) failures; exponential/linear backoff honoring `Retry-After`; retryable failures keep the same events queued/stored for a later, separate flush attempt; success removal by identity/stable-id (not index) so concurrently-captured events aren't confused with the in-flight batch; terminal/exhausted failures drop the batch.
- **SDK currently:** In-memory `queue.Queue(max_queue_size=10000)` per lane; full-queue drops with a warning log (`_Lane.enqueue`) — no cross-restart persistence, which the spec allows. Retry classification in `consumer.py::is_retryable()` correctly treats network exceptions, 408/429, and 5xx as retryable and other 4xx (including 413) as terminal. Backoff is exponential, base-doubling, capped, and floors on server `Retry-After` — matches spec, and the dedicated feature-flags retry path (`request.py::flags()`) implements a separate, precisely-specified 300ms/600ms-doubling, 502/504-only, max-one-retry-by-default policy matching a newly-added spec requirement exactly. Deviation (unchanged from previous audit): retries happen **synchronously inside the same blocking `_send()`/`upload()` call** on the already-dequeued batch, not by re-enqueueing into `self.queue` for a later, independent `Consumer.next()` flush cycle as the spec's general model describes; once dequeued, an item is never returned to the queue, and if all attempts fail within that one call, the batch is permanently dropped (via `on_error`), not preserved for a subsequent independent flush. The "concurrent events not mistaken for in-flight batch" requirement is naturally satisfied by `queue.Queue.get()`'s removal-based dequeue. No 413-shrink-and-retry (optional per spec), consistent with the Event Batcher finding (n13).
- **Backwards compatibility:** Needs deprecation path — converting to a true requeue-for-next-flush model changes `on_error` callback timing and consumer-thread blocking semantics (currently blocks synchronously through multiple attempts × capped backoff), an observable behavior change for existing integrations that time or depend on current `on_error`/blocking timing.
- **Remediation:** If pursued, introduce a requeue-on-exhaustion path as an opt-in mode (e.g. a new constructor flag) rather than changing the default synchronous-retry-then-drop behavior, to avoid silently changing blocking/timing semantics for existing integrations.

**New gap 2026-11-02 — ingestion retry backoff is not jittered.** sdk-specs
[#132](https://github.com/PostHog/sdk-specs/pull/132) added "Ingestion retry backoff is jittered"
(SHOULD-tier). `capture_v1._backoff()` (`capture_v1.py:424-439`) computes
`min(2**attempt_index, _MAX_BACKOFF_SECONDS)` and sleeps `max(configured, clamped_retry_after)` —
correct exponential progression, correct `Retry-After`-as-floor, correct shared ceiling, but **no
randomness anywhere**: `grep -n "jitter\|random" posthog/consumer.py posthog/_async_consumer.py
posthog/request.py` returns nothing. Every client refused during an outage therefore returns on the
same schedule. Backward-compatible: multiplying the computed delay by a factor drawn from `[0.75,
1.25]` before the `Retry-After` floor is applied changes no public surface and keeps the ceiling,
since the spec explicitly requires jitter to scale the computed delay rather than replace it.

### n17 — Evaluate Flags (🟡 Partial, downgraded from ✅ on new spec text)
- **Spec requires:** The snapshot API's "Evaluation identity, inputs, and data sources" requirement obliges an SDK with a successful local-definition refresh lifecycle to retain **negative knowledge**: remember that a requested key was absent from both the loaded definitions and a clean remote fallback, in a finite-capacity in-memory store cleared on each successful definitions refresh, and coordinate concurrent probes for the same key so one missing key does not re-probe `/flags` on every call.
- **SDK currently:** The snapshot itself is strong and the rest of the capability is met: `posthog/feature_flag_evaluations.py` gives a frozen point-in-time result with `is_enabled(key, default_value=False)`, `get_flag`, `get_flag_payload`, `keys()`, `only(keys)` (which drops unknown keys with a logged diagnostic, `:149-159`), `only_accessed()`, lazy `$feature_flag_called` via `_record_access`, and `flag_missing` error bookkeeping (`:259-266`); `Client.evaluate_flags()` falls back to the ambient context distinct id and returns an empty no-op snapshot with no `/flags` request when no identity resolves (see [n3]). What is missing is the negative-knowledge machinery: `grep -rniE 'missing_key|negative_knowledge|unknown_key|in_flight'` over non-test source returns no store, no definitions generation counter and no in-flight probe map. A key that exists in neither the local definitions nor a clean remote response is re-probed on every call for the lifetime of the process.
- **Backwards compatibility:** Backward-compatible — a bounded in-memory missing-key set keyed by definitions generation, plus a per-key in-flight map, is additive and changes no public surface; it only removes repeated network calls.
- **Remediation:** Add a capacity-bounded missing-key store cleared whenever `poller`/`flag_definition_cache` completes a successful definitions refresh, consult it before the remote probe, and coordinate concurrent probes for the same key through a per-key lock. This is the same gap recorded for posthog-php, posthog-ruby, posthog-go and posthog-dotnet — python is the fifth server SDK checked and the fifth to lack it.

**Second gap added 2026-11-02 — snapshot reads take no feature-flag-event option.** sdk-specs
[#111](https://github.com/PostHog/sdk-specs/pull/111) added "Snapshot feature flag event control":
the snapshot's enablement and value accessors SHALL accept an optional per-read
`send_feature_flag_events`, while the payload accessor, key enumeration and in-memory filters SHALL
NOT. `FeatureFlagEvaluations.is_enabled(key, default_value=False)` and `get_flag(key)`
(`feature_flag_evaluations.py:98`, `:116`) take no such argument, so a caller cannot suppress
`$feature_flag_called` for a single snapshot read the way the single-flag getters already allow via
`send_feature_flag_events`. `get_flag_payload`, `keys()` and `only()` correctly take no option, which
is the other half of the requirement. Backward-compatible: a keyword-only argument defaulting to the
client-level behavior is additive. The negative-knowledge gap below is unchanged — and note that
**posthog-java now implements it**, so python is no longer one of a uniform set (see
[posthog-java.md#n27](posthog-java.md)).

### n18 — HTTP Client (🟡 Partial, downgraded from ✅ on new spec text)
- **Spec requires:** Since PR [#110](https://github.com/PostHog/sdk-specs/pull/110): a flag evaluation request retries transient transport conditions (network error, reset, timeout, DNS/socket/TLS failure) and 502/504, but **a connection refused by the destination (`ECONNREFUSED`) is not transient — the SDK SHALL NOT retry it and SHALL surface it as the flag error immediately** ("exactly 1 feature flag request should be sent").
- **SDK currently:** `posthog/request.py::flags()` retries on a blanket `except (requests.exceptions.ConnectionError, requests.exceptions.Timeout)` (`:342`). `requests.exceptions.ConnectionError` is the wrapper `requests` raises for *every* `urllib3` connection failure, including a refused connection (`ConnectionRefusedError` → `NewConnectionError` → `ConnectionError`), so a refused flags request is retried on the 300 ms/600 ms schedule instead of failing immediately. Everything else in the requirement is correct: the `_FEATURE_FLAGS_RETRY_HTTP_STATUSES` set is the 502/504 pair, timeouts and genuine network errors retry, the backoff schedule (`_feature_flags_retry_delay`, `:310`) matches, and non-retryable `APIError`s propagate on the first attempt.
- **Backwards compatibility:** Backward-compatible — narrowing the caught exception is a behavior change only for the refused-connection case the spec now names, and it strictly reduces requests and latency.
- **Remediation:** Before retrying a `requests.exceptions.ConnectionError`, walk `exc.__cause__`/`args` for a `urllib3` `NewConnectionError` wrapping an OS `ConnectionRefusedError` (errno `ECONNREFUSED`) and re-raise immediately in that case; keep the retry for DNS, TLS, reset and timeout failures.

**Re-verified 2026-11-02 at `dca22075` — unchanged, and the new compression requirement is met.**
`request.py:356` still catches `requests.exceptions.ConnectionError` wholesale on the flags retry
path, so a refused connection is still retried; the row stays 🟡 for that reason alone. sdk-specs
[#81](https://github.com/PostHog/sdk-specs/pull/81) ("Request body compression and its opt-out") adds
no gap: it lets server SDKs default to no compression and expose the control as a boolean or an enum,
and posthog-python ships both — a `gzip` boolean on the legacy `/batch/` path (`request.py:233-264`,
setting `Content-Encoding: gzip` and falling back to the uncompressed body with a warning when the
encoder raises, which the requirement explicitly permits) and a `CaptureCompression` enum
(`capture_compression.py`, members `none`/`gzip`/`deflate`/`zstd`) on the v1 path. Nothing downgrades
to uncompressed-and-resend after a server rejection.

### n19 — Local Feature Flag Evaluator (🟡 Partial, downgraded from ✅ on new spec text)
- **Spec requires:** Two requirements added since the last audit. **Experiment holdouts** (PR [#76](https://github.com/PostHog/sdk-specs/pull/76)): a flag configured with a holdout must evaluate the holdout before its release conditions so the local answer matches the backend. **Group keys are rendered for bucketing like the flags service** (PR [#89](https://github.com/PostHog/sdk-specs/pull/89)): a group key is rendered with the service's canonical representation — a JSON string contributes its unquoted contents, a JSON number its canonical JSON encoding — and a key of any **other** type is treated as unresolved context: the condition is inconclusive, remote evaluation stays eligible, the key is *not* rendered with a host-specific spelling, and nothing crashes.
- **SDK currently:** **Holdouts are implemented, and this is the first server SDK in this matrix where they are** — `posthog/feature_flags.py:124-156` hashes `holdout-<value>` with the service's `-` separator (the comment calls out that the separator is the whole point), reads `filters.holdout`'s `exclusion_percentage`/`id`, and `match_feature_flag_properties` evaluates it *before* the condition loop (`:405-408`), returning the `holdout-<id>` variant. The group-key rule is where it falls short: `client.py:3584-3598` passes `group_key = groups[group_name]` straight through as `bucketing_value`, and `_hash()` (`feature_flags.py:117-119`) interpolates it into an f-string. A string or `int` key therefore renders correctly (`42` → `"42"`, matching the canonical JSON number encoding and so bucketing identically to remote evaluation), but an unsupported type is rendered with Python's own spelling rather than being treated as unresolved: a boolean group key `True` buckets on the literal `"True"` — a host-specific spelling no other SDK or the service would produce — instead of making the condition inconclusive and leaving remote evaluation eligible. Nothing crashes, which is the other half of the requirement, and the SDK has a correct canonical JSON renderer already (`_json_value_to_string`, `feature_flags.py:587-601`) — it is simply not on this path.
- **Backwards compatibility:** Backward-compatible — today's behavior for a non-string, non-numeric group key is a silent disagreement with the backend, so changing it to inconclusive-plus-remote-fallback corrects a wrong answer rather than removing a relied-on one.
- **Remediation:** In `client.py`'s group branch, render `group_key` through the existing canonical JSON renderer when it is a string or a number, and raise `InconclusiveMatchError` for any other type (including `bool`, which must be checked before `int` in Python) so the flag falls back to `/flags`.

**Re-verified 2026-11-02 at `dca22075` — unchanged.** `client.py:3928-3938` still passes
`group_key = groups[group_name]` directly as `bucketing_value`, and `_hash()`
(`feature_flags.py:151-156`) still interpolates it into an f-string, so a group key that is neither a
string nor a number is rendered with Python's own spelling instead of leaving the condition
inconclusive. `resolve_bucketing_value()` (`feature_flags.py:446-466`) was added since the last audit
but handles only the `device_id` bucketing identifier and is not on the group branch. Holdouts remain
implemented and correct.

**Re-scored 2026-11-30 at `52d3076e` against four `local-feature-flag-evaluator` changes. Still 🟡;
one of the four is implemented, three are not, and the group-key gap above is unchanged.**

- **Unsupported property-filter types ([#245](https://github.com/PostHog/sdk-specs/pull/245)) —
  implemented** in 8.2.8, and python's version is the cleanest of the three server SDKs audited this
  run: `_PROPERTY_FILTER_TYPES = (None, "", "person", "group")` with
  `_assert_property_filter_type_supported()` raising `unsupported_definition`
  (`posthog/feature_flags.py:800-812`). A `person_metadata` cohort leaf is inconclusive instead of
  being matched against a same-named caller property, a later condition can still decide the flag,
  and a missing, null or empty `type` keeps its person-filter handling exactly as the requirement
  allows.
- **Known-absent property keys ([#233](https://github.com/PostHog/sdk-specs/pull/233)) and the
  condition-value rule ([#239](https://github.com/PostHog/sdk-specs/pull/239)) — absent.**
  `grep -rn 'known_absent' posthog/` returns zero matches: no known-absence argument on
  `get_feature_flag`/`get_all_flags`/`evaluate_flags`, no operator table for a listed key, and no
  `person_property_keys_known_absent` / `group_property_keys_known_absent` on the remote fallback
  body.
- **A dependency is evaluated in the caller's context ([#246](https://github.com/PostHog/sdk-specs/pull/246)) —
  not implemented, and the code says so in a comment.** `_evaluate_dependency()`
  (`posthog/feature_flags.py:406-456`) sets `dep_bucketing_value = distinct_id` whenever the
  referenced flag has its own `aggregation_group_type_index`, under the comment "Group flags should
  continue bucketing by the group key from the current evaluation context", and passes the caller's
  `properties` map through unchanged. The requirement is the opposite: the referenced flag is
  evaluated "as if it were evaluated directly with the same inputs, using **its own** aggregation,
  property context, bucketing identifier, and known-absent keys". So a person-aggregated flag that
  depends on a group-aggregated flag hashes the distinct id and reads person properties for the group
  flag, producing a local answer `/flags` disagrees with.
- **Flag-level group aggregation returns `false` before the conditions run.** `_compute_flag_locally`
  returns `False` outright when the flag's group type is not in `groups`
  (`posthog/client.py:4624-4632`). #246 removed that rule: a condition whose effective aggregation has
  no usable group key does not match, and the **remaining conditions still evaluate**, so a person
  condition on a flag with flag-level group aggregation can still match. Two further sub-rules are
  also unmet: a usable group key is a non-empty string or a number (python accepts whatever is in
  `groups[...]`, which is the same root cause as the group-key rendering gap above), and a flag with
  a holdout above 0% whose flag-level group has no usable key must be **inconclusive with
  `missing_context`** rather than `False` — python has the `MISSING_CONTEXT` reason
  (`posthog/client.py:4628-4638` uses it only for missing group *properties*) but not this case.

**Backwards compatibility (the open items):** Backward-compatible. Each changes only answers that
disagree with `/flags` today, or adds optional input.

**Remediation (the open items):** In `_evaluate_dependency`, resolve the referenced flag's own
aggregation, group properties and bucketing key from the call's `groups`/`group_properties` before
calling `match_feature_flag_properties`, instead of forwarding `distinct_id` and the caller's
`properties`. Move the flag-level group resolution in `_compute_flag_locally` into the condition
loop so a condition with no usable key is skipped rather than deciding the flag, and raise
`InconclusiveMatchError(reason=MISSING_CONTEXT)` for the holdout case. Accept an optional
known-absence listing and consult it before the condition value is parsed, sending it on the remote
fallback.

### n20 — MCP Analytics (🟡 Partial, new row)
- **Spec requires:** The spec's applicability table names `posthog.mcp` (inside `posthog`) as one of three in-scope packages. Every `$mcp_tool_call` carries `$mcp_tool_name`, `$mcp_is_error`, `$mcp_duration_ms`, `$mcp_source: "posthog_mcp_analytics"`, `$session_id` and a request-start `timestamp`; events serialize to at most 102,400 bytes with a normative shrink order; `$lib` is `posthog-<runtime>-mcp`; automatic instrumentation **SHOULD** emit `$mcp_input_required` and `$mcp_unknown_tool`, and the rule that no `$mcp_tool_call` is sent for an `input_required` round, a task handle, or an unknown tool **applies to every SDK**; and where the SDK emits an `$exception` side-car it SHALL follow `exception-event-metadata` with `$exception_source: "mcp.tool_call"`, `mechanism.handled: true`, and `mechanism.synthetic: true` only for an `isError` result that carried no thrown error.
- **SDK currently:** A substantial first implementation — `posthog/mcp/` is ~40 modules covering FastMCP, low-level and v2 instrumentation, injected `context`/`llm_model`/`conversation_id` arguments, session identity and token handling, transport identity, sanitization, truncation, and the `send_feedback`/`get_more_tools` virtual tools. The required vocabulary is in place (`constants.py:63` `$mcp_tool_call`, `POSTHOG_MCP_ANALYTICS_SOURCE = "posthog_mcp_analytics"`, `POSTHOG_MCP_LIB_NAME = "posthog-python-mcp"`, `INACTIVITY_TIMEOUT_IN_MINUTES = 30`, and the full `$mcp_*` property set), and the event size bound is implemented at the spec's exact value (`_truncation.py:28`, `MAX_EVENT_BYTES = 102_400`). Two gaps. (1) **Neither SHOULD-tier optional event ships:** `PostHogMCPAnalyticsEvent` (`constants.py:49-66`) declares `$mcp_custom`, `$mcp_feedback`, `$mcp_initialize`, `$mcp_missing_capability`, `$mcp_prompt_get`, `$mcp_prompts_list`, `$mcp_resource_read`, `$mcp_resources_list`, `$mcp_tool_call` and `$mcp_tools_list` — there is no `$mcp_unknown_tool` and no `$mcp_input_required`, and `grep -rn input_required posthog/mcp` returns one unrelated docstring (`_instrument_v2.py:394`). This is the same gap posthog-js and posthog-go carry. (2) **The `$exception` side-car omits its capture-boundary metadata:** `_exceptions.py` builds `{"$exception_list": [...], "$exception_level": "error"}` with `mechanism` fixed at `{"type": "generic", "handled": True}` and never sets `$exception_source: "mcp.tool_call"`; `synthetic` is never set at all, so the spec's distinction between a thrown error and an `isError` result with no thrown error is not expressed. `$exception_level: "error"` is correct.
- **Backwards compatibility:** Backward-compatible — both gaps are additive: new event names alongside the existing ones, and extra keys on an event the SDK already builds. No existing property changes meaning.
- **Remediation:** (1) Emit `$mcp_unknown_tool` for a call naming a tool the server has not registered (the ownership probe in `_instrumentation.py:962-983` already answers the "is this one of yours?" question for virtual tools and is the natural place to reuse), and `$mcp_input_required` per `input_required` round, declaring the matching `@mcp_unknown_tool_capable` / `@mcp_input_required_capable` acceptance tags; confirm on the same change that an unknown tool is not reported as a failed `$mcp_tool_call`, which is forbidden for every SDK regardless of capability tags. (2) In `_exceptions.py`, set `$exception_source: "mcp.tool_call"` and set `mechanism.synthetic` to `True` only on the `CallToolResult`/`isError` branch (`_is_call_tool_result`), leaving it unset on the thrown-error branch.

**Re-scored 2026-11-30 at `52d3076e`. Still 🟡. One recorded gap closed, one still open, and this
cycle's four `mcp-analytics` changes open two more.**

- **`$mcp_unknown_tool` — now emitted.** `_instrumentation.py:640` records a failed call as
  `$mcp_unknown_tool` when the tool does not exist, and `_posthog_events.py:37` maps the event type
  to the wire name. Half of gap (1) from the 2026-11-02 note is closed.
- **`flush()` — conforms** ([#249](https://github.com/PostHog/sdk-specs/pull/249), which was written
  partly from this SDK). 8.3.0's `McpAnalytics.flush()` waits for in-flight MCP captures and then
  flushes the PostHog client, and never raises — a failed client flush is logged. The spec records
  two residual known gaps, both still present: `flush()` waits only for captures on the event loop it
  runs on, and `PostHogMCP.shutdown()` has no deadline.
- **New gap: `$mcp_session_source` is never emitted.** The property reference marks it `required`-ish
  ("should, from automatic instrumentation", on *all* events) with the values `"host"`,
  `"client_metadata"`, `"conversation"`, `"transport"` and `"generated"`. `posthog/mcp/constants.py`
  declares no such property — `grep -rn 'mcp_session_source' posthog/mcp/` returns zero matches — and
  the only `*_source` on the wire is `$mcp_llm_model_source`. The SDK *does* track the equivalent
  state internally (`session.py:130-155` sets `data.session_source` to `token`/`mcp`/`generated`), so
  the information exists and is simply not reported.
- **New gap: no client conversation ids.** [#175](https://github.com/PostHog/sdk-specs/pull/175),
  [#176](https://github.com/PostHog/sdk-specs/pull/176) and
  [#261](https://github.com/PostHog/sdk-specs/pull/261) define a six-row table of `_meta` keys the
  SDK reads for a client's own conversation id — `openai/session` (ChatGPT and other OpenAI clients),
  `sessionId` (Codex), `vscode.conversationId`, `com.anthropic/session` (Claude) and
  `gen_ai.conversation.id` (Cursor) — each gated on a `User-Agent`/client-name recognition rule, each
  winning over a conversation handle, with the session derived from `"<key>:<value>"` and the value
  itself never sent. `grep -rn 'openai/session\|com.anthropic/session\|gen_ai.conversation.id' posthog/mcp/`
  returns zero matches. python mints and echoes its own handle (`_conversation_id.py`) but reads no
  client id, so a ChatGPT, Claude or Cursor conversation is grouped by handle or transport instead,
  and a handle-free client still gets `conversation_id` advertised and minted.
  **posthog-ruby implements the whole table** (`lib/posthog/mcp/client_conversation.rb`) and is the
  natural model.
- **Still open: `$mcp_input_required`** (a `SHOULD`) — `grep -rn 'input_required' posthog/mcp/` finds
  one unrelated docstring. And **the `$exception` side-car still omits `$exception_source:
  "mcp.tool_call"` and never sets `mechanism.synthetic`** (`posthog/mcp/_exceptions.py:20-37` builds
  only `$exception_list`/`$exception_level`), so a thrown error and an `isError` result with no
  thrown error remain indistinguishable. Unchanged from 2026-11-02.
- **In-tool custom events.** [#227](https://github.com/PostHog/sdk-specs/pull/227) records that
  posthog-python already keeps an in-tool custom event in its call's session
  ([posthog-python#1193](https://github.com/PostHog/posthog-python/pull/1193)) and names the
  remaining work: resolve the call's *identity* before the tool body runs, so those events carry it.
  That is still outstanding.

**Backwards compatibility:** Backward-compatible throughout — `$mcp_session_source` and
`$exception_source` are new properties on events the package already builds, `$mcp_input_required` is
a new optional event, and reading a client conversation id adds a rung above the existing handle
resolution and adds nothing the MCP client can see.

**Remediation:** Report the `session.py` source state as `$mcp_session_source` on every event, with
the internal `token`/`mcp` states mapped to `transport`. Port the client-conversation-id table as a
new `posthog/mcp/_client_conversation.py`, matching rows in table order, deriving `$session_id` from
`"<key>:<value>"`, suppressing `$mcp_conversation_id` on a call that carries one, treating ChatGPT as
handle-free, and stripping the key before `$mcp_parameters` and the host callbacks see it. Then the
two items carried forward: `$mcp_input_required`, and `$exception_source`/`mechanism.synthetic` in
`_exceptions.py`.

### n21 — Emails (✅ Pass, new row)
- **Spec requires:** Server SDKs only. An `emails` surface on the client with `send` and `get`; the
  `secretKey`/`appHost`/timeout/retry client options with a 15-second and 2-retry default; the exact
  two HTTP paths; a per-call idempotency key defaulting to a UUID v4 and reused across every attempt
  of one call; and the normative response → error-name table.
- **SDK currently:** `posthog/emails.py` (942 lines) implements the contract as written, and this is
  one of the spec's two named reference surfaces. `_SEND_PATH = "/api/projects/@current/messaging/send/email/"`
  and `_STATUS_PATH = "/api/projects/@current/messaging/emails/{message_id}/"` (`:114-115`) match
  exactly; the send body is built as `{"template": {...}, "to", "message_data", "identifiers":
  {"distinct_id"}}` (`:247-250`); `idempotency_key` defaults to `str(uuid4())` and is validated to 1–255
  visible ASCII characters (`:229-235`) and carried on every attempt via `_headers()` (`:452-458`);
  client options are `secret_key`, `app_host`, `email_request_timeout_seconds=15`,
  `email_request_max_retries=2` (`client.py:724-735`), exactly the spec's names and defaults. The
  error-name mapper (`:285-319`) reproduces the spec table row for row, including the two 409
  branches (`template_outdated` → `validation_error`, otherwise `concurrent_idempotent_requests`), the
  two 422 branches (`idempotency_key_reused` → `invalid_idempotent_request`, otherwise
  `validation_error`), and the two 429 branches (`quota_limited` → `monthly_quota_exceeded`, otherwise
  `rate_limit_exceeded`). A `Retry-After` longer than 30 seconds raises immediately rather than
  sleeping. Both sync (`Emails`) and async (`AsyncEmails`) surfaces exist, with a standalone client
  that captures no events, as the spec's MAY allows.
- **Backwards compatibility:** n/a — Pass.

### n22 — AI Datasets (✅ Pass, new row)
- **Spec requires:** Server SDKs *that implement* AI dataset management. Reference surface
  `OfflineEvaluations.datasets` / `AsyncOfflineEvaluations.datasets`; the documented operation set with
  its per-operation default limits and page caps; stable item identity with immutable versions and
  `base_version` optimistic concurrency; revision-pinned snapshots; explicit pagination.
- **SDK currently:** `posthog/ai/evaluations/_datasets.py` + `_async_datasets.py` + `_dataset_types.py`
  (990 lines, all added since the last audit) are the spec's reference implementation and match it on
  the details that are cheapest to get wrong. Defaults line up operation by operation: `list`
  `limit=50` capped at 100 (`:93`, `:104`), `list_revisions` `limit=50` capped at 100 (`:166-170`),
  `list_items` `limit=25` capped at 25 (`:188-198`), `list_item_versions` `limit=25` capped at 100
  (`:343-347`). `snapshot()` (`:359-402`) pins a revision and pages `list_revisions` forward through
  `next_offset`; `Snapshot.iter_items(page_size=25)` (`:420-436`) iterates lazily off the same pinned
  revision. `EvaluationItem.from_dataset_item` (`_types.py:142-181`) refuses an archived item, copies
  input/expected output/metadata, defaults `case_key` to `client_item_id or id`, and never substitutes
  source output or provenance — exactly the "convert dataset cases into independent executions"
  requirement.
- **Backwards compatibility:** n/a — Pass.

### n23 — AI Scorers (✅ Pass, new row)
- **Spec requires:** Server SDKs *that implement* AI scorer management. `scorers` with
  create/get/list/update/create_version/get_version/list_versions; `list` defaulting to `limit=100`,
  `offset=0`, `tag_match="any"`; definition **offsets** and version **cursors** kept distinct;
  `base_version` as an optional concurrency guard on version creation; detached, validated return
  values.
- **SDK currently:** `posthog/ai/evaluations/_scorers.py` (585 lines) implements all seven operations
  on both sync and async surfaces. `list(limit=100, offset=0, …, tag_match="any")` (`:316-343`) matches
  the spec's defaults exactly, and the offset/cursor split is real rather than nominal: scorer pages
  carry `next_offset` derived from the server's `next` link (`:124`, `_next_offset`) while version
  pages carry `next_cursor` (`:132`) and `list_versions(scorer_id, limit=50, cursor=None)`
  (`:411-419`, `:575-583`) sends `cursor`, never `offset`. `create_version` takes an optional
  `base_version` validated as a positive integer and sends it only when supplied (`:192-199`), which is
  the spec's "optional concurrency guard". The three `kind` configurations are modeled as typed
  structures in `_scorer_types.py`.
- **Backwards compatibility:** n/a — Pass.

### n24 — Offline Evaluations (✅ Pass, new row)
- **Spec requires:** Server SDKs *that implement* offline evaluation uploads. Acknowledged
  project-bound client with `timeout=15`/`max_retries=3` defaults; immutable execution declarations
  restorable exactly; bounded, independently replayable upload chunks; partial bulk failure exposing
  exact recoverable work; and — added by [#149](https://github.com/PostHog/sdk-specs/pull/149), the
  newest requirement in this capability — per-item `model_version` with experiment fallback, which
  must survive serialization and replay and must be rejected locally when two results declare
  conflicting models for one item UUID.
- **SDK currently:** `posthog/ai/evaluations/_client.py` + `_types.py` + `_serialization.py` implement
  the capability, and the #149 requirement specifically is met end to end. `EvaluationItem.__init__`
  takes `model_version` and runs it through the shared `_identifier()` validator alongside `case_key`
  and the dataset identifiers (`_types.py:107`, `:111-118`), so an empty string, a non-string, or a
  >255-character value fails locally before any I/O, and a valid value is stored verbatim in the
  item's immutable encoded JSON — which is also what `to_dict()`/`from_dict()` round-trip, so a saved
  declaration restores its model with its original execution UUID. `from_dataset_item` accepts
  `model_version` and documents that omitting it inherits the experiment default "never dataset
  metadata or source traces" (`:160-165`). `_chunks()` (`_client.py:98-135`) validates the **whole**
  finite submission before sending any chunk — rejecting a duplicate item/scorer-version pair and
  raising "Conflicting declarations for the same item UUID" when two results carry different encoded
  declarations for one item — and then repeats each item declaration in every chunk its results land
  in, accounting for the repeated bytes in the size budget, so each chunk is independently replayable
  after a lost acknowledgment. `BulkUploadError` exposes `failed_chunk` and `pending_results`
  (`_types.py:347-367`), and `pending_results` is sliced from the original prepared sequence
  (`_client.py:263`), so retried work preserves its model declarations unchanged.
- **Backwards compatibility:** n/a — Pass.

**[n22]–[n24] re-verified 2026-11-30 at `52d3076e` against this cycle's two AI changes. All three rows stay ✅.**

- **Project secret keys for evaluations ([#254](https://github.com/PostHog/sdk-specs/pull/254)).**
  The three specs moved from "personal key with scope X" to "scope X on a project secret API key or
  a personal API key", and offline-evaluations added "The SDK SHALL send the configured personal or
  project secret key as a bearer token for each operation and surface the service's permission error
  if its scopes are insufficient." posthog-python's client already takes one `secret_key` and does
  not care which kind it is: `OfflineEvaluations(project_id=…, secret_key=…)` documents "Pass a
  personal API key or a project secret API key for this project"
  (`posthog/ai/evaluations/_client.py:648`), and `_BearerAuth` sets
  `Authorization: Bearer {secret_key}` on every request through the shared transport
  (`_transport.py:160-185,254-271`), sync and async. `_validate_options` already rejects an empty or
  whitespace-bearing credential (`_transport.py:50-63`). Permission failures surface as the existing
  structured API errors. Nothing needed changing.
- **Experiment scorer formulas and suite defaults
  ([#256](https://github.com/PostHog/sdk-specs/pull/256)) — implemented in 8.4.0.** `ScorerScope`
  defaults to `"item"` on create, `validate_composition` and both record types, and older responses
  that omit it read back as `item` (`_scorers.py:202,238,307-316,426-433`; `_scorer_types.py:181,199`).
  The list filter carries scope alongside tag and offset (`_scorers.py:390-406`). Composition inputs
  carry the required statistic from the spec's exact set —
  `ExperimentScoreStatistic = Literal["pass_rate", "mean", "true_rate", "category_rate"]`
  (`_scorer_types.py:15`) — with `category` accepted only for `category_rate` and rejected otherwise
  (`_scorers.py:105-131`). `apply_to_suite_keys` is threaded through create, metadata update and
  version creation, distinguishing an omitted selection from an explicit empty list via an `_OMITTED`
  sentinel (`_scorers.py:308-320,339-356`), `suite_version_id` is accepted on update, and
  `assigned_suite_keys` is read back only when the field is present
  (`_scorer_types.py:160,183`; `_scorers.py:227-228`) — the "distinguish an absent field from a
  returned empty list" requirement.
- **Pinning an experiment scorer on creation.** `experiment_scorer_version_id` is an experiment
  option (`_types.py:42,52`) and `_experiment_option` sends `None` as an explicit JSON null and any
  other value as a UUID (`_client.py:97-98`), which is exactly the "omission omits the field, an
  explicit null is sent as null" rule. It is carried in the prepared submission, so a replay after a
  lost response resends the same selection.

### n25 — Experiment Exposure (✅ Pass; was 🟡)

- **Spec requires:** `openspec/specs/experiment-exposure/spec.md`, applicability `both` but
  conditioned on reading `/flags?v=4` records. A tracked read whose evaluation details are a
  config version 2 record with `reason.code` `experiment_split`, `metadata.rule_type` `experiment`, a
  present `rule_id` and a variant key SHALL emit one `$experiment_exposure` alongside its
  `$feature_flag_called`, deduped on its own key, failing closed on a malformed split. Crucially for
  a server SDK: **"Server SDKs that evaluate config version 2 flags locally send the same exposure
  with `locally_evaluated` true."**
- **SDK currently:** The **remote path is the most complete implementation of this contract in the
  matrix**, ahead of posthog-node's. `_rule_attribution()` (`posthog/client.py:565-605`) reads the
  record rather than the returned value, maps each reason code to the rule types it allows
  (`_RULE_TYPES_BY_REASON_CODE`, `:470-479`), treats a non-UUID `rule_id` as missing, and returns a
  variant key only for a complete split — a malformed split reports the reason and no rule, and sends
  no exposure, which is the fail-closed rule. The exposure itself is deduped on
  `(key, groups, 2, rule_id, variant_key)` in a dict kept separate from `$feature_flag_called`'s
  (`:1490`, `:849-862`), so one assignment is one exposure however often it is read; the dedupe key is
  reserved before capture under a lock so concurrent reads send it once; `_EXPOSURE_FORBIDDEN`
  (`:498-507`) pins the properties the event must never carry even from a super property; and the
  pair is captured independently so a failure of one does not suppress the other.
  **The gap is local evaluation.** A locally evaluated read produces no `FeatureFlag` details —
  `_compute_flag_locally` returns a bare value and `flag_details` stays `None`, so
  `value_from_details` is `False` (`posthog/client.py:4810-4830`) and `attribution` is `None`
  (`:742`). Every config version 2 experiment split that local evaluation resolves therefore sends
  `$feature_flag_called` with `locally_evaluated: true` and **no `$experiment_exposure` at all**.
  The SDK already carries `locally_evaluated` into `flag_identity` (`:752`), so the field the spec
  names is in place; the record that would trigger the event is not. This is the same gap recorded
  on posthog-node.
- **8.17.0 (`a9d7ff3e`), scored this run: the gap is closed exactly as the remediation proposed, and
  the row moves to ✅.** The config version 2 local evaluator returns a full `FeatureFlag` record
  rather than a bare value, so a locally evaluated read takes the same path a remote one does:
  `_locally_evaluate_flag` can return a `FeatureFlag` (`posthog/client.py:5206-5229`), the branch
  that handles it builds the result from the record and sets `value_from_details = True`
  (`:5229-5247`), and `value_from_details` is the one gate on `_rule_attribution(details)`
  (`:846`) and therefore on `$experiment_exposure`. `flag_was_locally_evaluated` (`:5218`) still
  carries `locally_evaluated: true` onto the paired `$feature_flag_called` (`:5815`), which is the
  shape the spec names: "Server SDKs that evaluate config version 2 flags locally send the same
  exposure with `locally_evaluated` true". The remote path's conformance, described above, is
  carried forward and was not re-derived. A config version 1 flag still returns a bare value and
  sends no exposure, which is correct — a config version 1 flag carries no experiment split.
  The same gap remains open on posthog-node, which has no config version 2 evaluator.
- **Backwards compatibility:** n/a — no gap remains. (Historical: the fix was additive.)
- **Remediation:** none.

### n26 — Get Remote Config Payload (🟡 Partial, new row)

- **Spec requires:** `openspec/specs/get-remote-config-payload/spec.md`, **server SDKs only**, naming
  `get_remote_config_payload(key)` as Python's surface. One `GET
  {host}/api/projects/@current/feature_flags/{flag key}/remote_config?token={project token}` with
  `Authorization: Bearer {secret key}`, no distinct id, no caching, no events. The flag key SHALL stay
  one path segment (encode it, or refuse it, and an SDK that encodes SHALL also refuse `.` and `..`).
  A disabled client **or one whose project token is empty or whitespace-only** SHALL send no request,
  checked before the secret key; a secret key that is absent, empty or whitespace-only counts as
  missing. The body SHALL be decoded as JSON and, **when that yields a string, parsed once more**,
  with a string that is not JSON returned unchanged.
- **SDK currently:** `Client.get_remote_config_payload(key)` (`posthog/client.py:5382-5420`) gets the
  shape right and the details half-right. The disabled check comes first and returns `None`
  (`:5401`), the secret key is checked before the request and logs a warning rather than raising
  (`:5404-5408`), the route and `token` query are correct, the key goes in the path and the secret
  key only in `Authorization: Bearer` (`posthog/request.py:377-391,411`), no distinct id is sent,
  nothing is cached and no event is captured, and any transport or status failure is caught and
  logged without reaching the caller (`:5418-5420`). **Three gaps.** (1) **The flag key is
  interpolated unencoded** into the path f-string (`posthog/request.py:387`), so `a/b` adds a
  segment, `a?b` adds a query and `..` walks the path — the same gap posthog-node carries, and the
  one php avoids with `rawurlencode()`. (2) **Blank credentials are not treated as missing.** The
  guard is `if self.personal_api_key is None` (`:5404`), so `""` or `"   "` sends
  `Authorization: Bearer ` to PostHog, and a project token of `"  "` is not checked at all. (3)
  **The second JSON parse is missing.** `remote_config()` returns `response.data`
  (`posthog/request.py:391`), which is `res.json()` — and since the endpoint answers with a JSON
  *string* holding the payload's JSON text, the caller gets that text rather than the decoded
  payload. php and the spec's own scenario table both decode twice.
- **Backwards compatibility:** Backward-compatible for (1) and (2) — both turn a request that cannot
  succeed, or one that leaves the intended route, into the existing warning-and-`None` path.
  **Needs a release note** for (3): a caller who has been compensating with their own
  `json.loads()` on the returned string would see a decoded value instead. The spec is unambiguous
  about which is correct, and the change is a bug fix rather than an API change, but it is the one
  item here that is observable to working code.
- **Remediation:** In `posthog/request.py:387`, `quote(key, safe="")` the flag key and refuse `""`,
  `"."` and `".."` before building the URL. Widen the two guards in `client.py` to treat a
  whitespace-only `personal_api_key` as missing and a whitespace-only `api_key` as a disabled client,
  token first. And in `remote_config()`, when `response.data` is a `str`, `json.loads` it once and
  return the result, falling back to the string unchanged when that raises.

<a id="n27"></a>

### n27 — Flag Rules V2 Local Evaluation (🟡 Partial, new row, scored at 8.17.0)
- **Spec requires:** `openspec/specs/flag-rules-v2-local-evaluation/spec.md`, applicability
  `server`. An SDK that implements the capability requests definitions with exactly one `v`
  parameter equal to `2` on every definitions request; reads the version 2 feed like the legacy one
  and loads every entry it can read; parses each config version 2 document once through a closed
  parser; evaluates rules and predicates in order against a partial property map; routes
  inconclusive and unsupported outcomes to the existing fallback paths; sends the config version 2
  attribution on `$feature_flag_called` and `$experiment_exposure`; and **reads dates in UTC**,
  because "the definitions feed does not carry" the project's timezone
  (`flag-rules-v2-local-evaluation/spec.md:342`).
- **SDK currently:** implemented, and the first implementation of this contract in the matrix.
  - **The feed.** `_load_feature_flags` requests
    `/flags/definitions?token=…&send_cohorts&v=2` on every load, poll and manual reload, with the
    ETag carried as before (`posthog/client.py:4762-4768`) — exactly one `v`, always `2`, and no
    option to send another value. The cache keeps config version 2 entries in a separate
    `flags_v2` field (`_V2_FLAGS_CACHE_FIELD`, `:239`, `:254`, `:4494`), as
    `flag-definition-loader` specifies, so a release that reads only `flags` never evaluates a
    definition it cannot read.
  - **The parser and evaluator.** `posthog/_feature_flags_v2.py` (1,674 lines) parses each document
    once (`_parse_config`, `:411`) into a typed `_Config`, and the parsed result is published with
    the definitions (`parsed_v2_definitions`, `client.py:2257-2266`, `:4545`, `:4690-4691`) rather
    than re-parsed per read. Outcomes are a closed union of evaluated, inconclusive, unsupported and
    error (`_Outcome`, `:256`), which is the shape the fallback requirement needs. A rule id that is
    not a UUID is rejected at parse time (`:596-599`), matching the fail-closed rule the remote path
    already applies.
  - **Events.** A locally evaluated config version 2 read produces a full record, so the attribution
    and `$experiment_exposure` reach the capture path — see [n25](#n25), which this closes.
  - **Gap: dates are read in the project's timezone, not UTC.** The merged spec says the evaluator
    "SHALL read a date … without an offset in UTC … and SHALL NOT use the host's timezone", on the
    stated premise that the feed does not carry the project's timezone. 8.17.0 reads a `timezone`
    field from the definitions feed (`_read_project_timezone`, `client.py:281-295`), threads it into
    the evaluation context (`_feature_flags_v2.py:378-389`), and resolves an offset-less date
    through it, raising an unusable-context error when it is unknown (`_timezone`, `:1459-1462`).
    A date value without an offset therefore resolves to the project's midnight, not UTC midnight —
    the opposite of the merged requirement for any project not on UTC. Relative dates are counted
    from UTC (`:807`), which conforms.
- **Backwards compatibility:** **Unknown — needs a human maintainer decision**, and the decision is
  most likely a spec change rather than an SDK change. The SDK is ahead of the spec here, not behind
  it: the merged text rules out the project timezone only because "the definitions feed does not
  carry it", and adds that "a later change can add the project's timezone to the feed as an optional
  field". The feed now carries it and the SDK reads it, which makes the local result *match* the
  flags service — the divergence the UTC rule accepts as a known cost. **[#305](https://github.com/PostHog/sdk-specs/pull/305)
  ("read local evaluation dates in the project's timezone that the feed names") is open and is
  exactly this change.** Scoring the cell 🟡 records the divergence from merged text; it is not a
  claim that posthog-python is wrong.
- **Remediation:** Merge [#305](https://github.com/PostHog/sdk-specs/pull/305), or close it and have
  posthog-python drop the project timezone. Do not change the SDK before that decision: the two
  readings give different results for any person whose date lies within the project's UTC offset of
  a rule boundary, so flipping it twice would move live flag evaluations twice. This is listed under
  "Scope decisions needed" in [README.md](README.md).
