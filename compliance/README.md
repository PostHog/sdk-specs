# SDK Compliance Matrix

Living record of how each in-scope PostHog SDK conforms to the cross-SDK contracts in
`openspec/specs/`. Maintained by a bounded weekly audit: **≤3 SDKs are deeply re-verified per
run** (spec-affected → code-changed → pending-initial-audit → staleness-backstop, in that
order), so every SDK gets re-checked roughly every 4 weeks rather than all at once. Per-SDK
detail — evidence, code references, and remediation for every non-Pass cell — lives in
`compliance/<sdk>.md`.

## Status legend

- ✅ **Pass** — SDK fully implements the contract.
- 🟡 **Partial** — implemented but deviates (missing option, different default, naming variance, incomplete semantics).
- ❌ **Fail** — not implemented, or behavior contradicts the spec.
- ➖ **N/A** — contract does not apply to this platform.
- ❓ **Unknown** — could not verify from available evidence; needs human review.

In-scope SDKs (referenced across `openspec/specs/`): posthog-js, posthog-python, posthog-node,
posthog-android, posthog-ios, posthog-flutter, posthog-kmp, posthog-react-native, posthog-php,
posthog-ruby, posthog-go, posthog-java, posthog-dotnet. **76 contracts** are tracked per SDK: the 76
capabilities listed in the root `README.md` table. **The contract list grew by one on 2026-12-28** —
Session Replay Network Timing ([#319](https://github.com/PostHog/sdk-specs/pull/319), refined by
[#345](https://github.com/PostHog/sdk-specs/pull/345) and
[#349](https://github.com/PostHog/sdk-specs/pull/349)), a real call on every mobile and hybrid SDK
and ➖ on browser and server SDKs. **The contract list grew by three this cycle** —
App Actions ([#329](https://github.com/PostHog/sdk-specs/pull/329)), Identity Resolution
([#297](https://github.com/PostHog/sdk-specs/pull/297)) and Workload Identity
([#314](https://github.com/PostHog/sdk-specs/pull/314)) — on top of the two added on 2026-12-05.
Two of the three are ➖ nearly everywhere: App Actions is iOS and Android only, and Identity
Resolution is a `backend` ingestion contract whose own text says "every SDK relies on this contract,
and no SDK implements it".

**posthog-kmp joined the matrix out of cycle.** Its first audit ([`posthog-kmp.md`](posthog-kmp.md),
2026-11-23 at tag 1.0.0) landed on `main` while this branch was open, settling the scope question the
previous run left open for it. It is a thirteenth slot in the ~4-week rotation.

**Row-count status (updated 2026-12-28).** Three of the thirteen SDKs carry all 76 rows —
posthog-react-native, posthog-kmp and posthog-ruby, this run's three. posthog-node, posthog-java and
posthog-flutter sit at 75 (owing only Session Replay Network Timing), six at 72 (posthog-android,
posthog-ios, posthog-python, posthog-dotnet, posthog-go, posthog-js) and posthog-php at 71. The missing rows are listed per SDK in "Queued for next run". **Flag Rules V2
Local Evaluation is ➖ on every client SDK** and a real call on each server SDK, now with both
outcomes represented: posthog-node implements it in full (✅) while posthog-java, posthog-dotnet and
posthog-go abstain correctly (🟡). **Session Replay Trigger Groups is ➖ on every server SDK** and a
real call on each client SDK. **App Actions is still ➖ everywhere** — the capability exists only on
iOS and Android, and neither has reached a rotation slot since it merged, so it has no real score
anywhere yet; it is the weakest spot in the matrix's contract coverage and leads the queue below. **Identity Resolution is ➖ on all thirteen** by its own text, and will stay that way.
**Workload Identity is ➖ wherever it has been scored**, as a `MAY` no server SDK has taken up.

**No SDK is pending its first audit.**

## This run (2026-12-28)

**Audited: posthog-react-native, posthog-kmp, posthog-ruby** — the full per-run cap of three.

**Why these three.** **posthog-react-native** hit rule 1 and rule 2 at once: four spec changes
merged in the last ten days name it by file and line — [#319](https://github.com/PostHog/sdk-specs/pull/319),
[#345](https://github.com/PostHog/sdk-specs/pull/345) and [#349](https://github.com/PostHog/sdk-specs/pull/349)
for network timing, [#338](https://github.com/PostHog/sdk-specs/pull/338) for mobile network
privacy — and the package moved 5.0.0 → 5.6.2 with its native plugin 3.0 → 3.2.0. **posthog-kmp**
was the stalest file in the matrix at five weeks, the lowest-scoring one, the only file never
re-read since its first audit, and it moved 1.0.0 → 1.5.0 with every pin raised. **posthog-ruby**
was named by [#331](https://github.com/PostHog/sdk-specs/pull/331), which wrote its exit flush into
`flush`'s natural-exit list, was four rotation weeks old, and had moved fifteen minor releases
(3.36.0 → 3.51.3). All three also owed the backfill: React Native and Ruby five rows each, KMP six.

**Contract growth.** One new capability, **Session Replay Network Timing**, so every audited file
goes to 76 rows. It is the first new contract in a while that is a *real* call on more than one or
two SDKs: every mobile and hybrid SDK owes a score, and two of the three audited this run had
shipped the feature since their last audit.

### Status changes (eleven cells, six of them new rows)

| SDK | Contract | Before | After | Why |
|---|---|---|---|---|
| posthog-react-native | Session Replay Trigger Groups | — | ✅ | **new row, and the matrix's first passing mobile score on this contract** ([n38](posthog-react-native.md)) |
| posthog-react-native | Session Replay Network Timing | — | 🟡 | new row: shipped on both platforms, five divergences the spec names ([n39](posthog-react-native.md)) |
| posthog-react-native | Setup | ✅ | 🟡 | new spec text: no `superProperties` option ([#245](https://github.com/PostHog/sdk-specs/pull/245)) |
| posthog-kmp | Session Replay Network Timing | — | 🟡 | new row: Android capture shipped in 1.5.0, delegate divergences inherited ([n39](posthog-kmp.md)) |
| posthog-kmp | Session Replay Trigger Groups | — | 🟡 | new row: inherited; the delegates' `$feature_flag_called` defect reaches KMP ([n40](posthog-kmp.md)) |
| posthog-ruby | Local Feature Flag Evaluator | 🟡 | ✅ | every open item closed in 3.37–3.51 ([n15](posthog-ruby.md)) |
| posthog-ruby | Get Feature Flag Payload | ❌ | ✅ | both non-conforming payload paths fixed ([n10](posthog-ruby.md)) |
| posthog-ruby | Get Feature Flag Result | 🟡 | ✅ | the shared `parse_payload` defect is fixed ([n11](posthog-ruby.md)) |
| posthog-ruby | Flag Definition Loader | ✅ | 🟡 | new spec text: the project timezone is not retained ([#305](https://github.com/PostHog/sdk-specs/pull/305), [n24](posthog-ruby.md)) |
| posthog-ruby | Setup | ✅ | 🟡 | new spec text: no `super_properties` option ([#245](https://github.com/PostHog/sdk-specs/pull/245)) |
| posthog-ruby | Flag Rules V2 Local Evaluation | — | 🟡 | new row: abstains correctly, as java, go and dotnet do ([n25](posthog-ruby.md)) |

**All three downgrades are new spec text, not regressions.** No SDK lost a row on a code change
this run. Setup moved on two files for the same reason — [#245](https://github.com/PostHog/sdk-specs/pull/245)
made the contract apply to server SDKs and added `superProperties`, which **neither of the two SDKs
with an existing ✅ has** — and Flag Definition Loader moved on
[#305](https://github.com/PostHog/sdk-specs/pull/305)'s project timezone. Both new requirements are
owed by every queued SDK too, so expect the same two moves to repeat.

### React Native is the only SDK that passes trigger groups on mobile, and the reason is instructive

Both native SDKs it embeds are 🟡 on Session Replay Trigger Groups for exactly one reason: their
flag leg reports `$feature_flag_called`, which [#312](https://github.com/PostHog/sdk-specs/pull/312)
forbids ([posthog-ios.md#n31](posthog-ios.md), [posthog-android.md#n41](posthog-android.md)).
React Native does not have that defect, because the hybrid requirement puts group evaluation in the
managed layer, and the managed layer reads flags through the shared core's
`getKnownFeatureFlags()` (`packages/core/src/posthog-core.ts:1394-1400`) — a plain read of the
stored values with no exposure reporting. The architecture the spec mandates removed the defect as
a side effect. posthog-kmp, which delegates group evaluation to the same two natives rather than
evaluating in its managed layer, inherits the defect in full. Two hybrid SDKs, opposite results,
from the same two delegates.

### posthog-ruby had the largest single-run improvement of any server SDK so far

Three rows up on code, and the worst half of a fourth closed. 3.37–3.51 shipped experiment holdouts
with the `missing_context` carve-out, dependency evaluation in the dependency's own context (this is
the SDK where [#246](https://github.com/PostHog/sdk-specs/pull/246) was *found*), known-absent
property keys end to end including the remote fallback body, per-condition group aggregation, and a
`parse_payload` that logs and returns `nil` instead of handing back a malformed string. That last
one alone closed an ❌ and a 🟡 and half of a third row. It also retires one of this matrix's
cross-cutting findings: **"every server SDK evaluates a flag dependency in the caller's context"**
(2026-11-30) is no longer true of every server SDK.

### Two SDKs shipped mobile network capture, and the spec is already stale against one of them

`session-replay-network-timing` states that posthog-kmp's `captureNetworkTelemetry` "applies on iOS
only", that it is pinned to posthog-ios 4.2.0, and that on Android posthog-kmp "ignores the option
and does not capture network timing" because it "exposes no accessor or interceptor factory"
(`openspec/specs/session-replay-network-timing/spec.md:22-29`). **All three statements are out of
date**: posthog-kmp 1.5.0 ships `PostHogOkHttpInterceptor` on Android bound to the KMP-created
instance through `PostHogNetworkBinding`, and pins posthog-ios 4.8.0. posthog-react-native's Android
capture is likewise new (`@posthog/react-native-plugin` 3.2.0), and the spec does describe that one
correctly.

### What this run deliberately did not do

- It did not re-read posthog-kmp's other 68 rows. They carry forward from 1.0.0 across five
  releases of raised pins and are now the least trustworthy rows in the matrix; posthog-kmp should
  take a **full** slot, not a targeted one, next time its turn comes. The caveat the previous run
  wrote for posthog-flutter now applies here, more strongly.
- It did not re-derive posthog-flutter's or posthog-node's Session Replay Network Timing rows. They
  are among the files still one row short, and posthog-flutter's is a real call — the spec names its
  `posthog_dio` and `posthog_http` hooks as in scope and its `captureNetworkRequest` as out of it.
- It did not score the mobile header/body half of
  [#338](https://github.com/PostHog/sdk-specs/pull/338) on posthog-ios or posthog-android, which is
  where the mandatory redaction, size-limit and body-eligibility rules actually land.
- **Nothing resolved to ❓, for the fourth run running.** Every cell this run touched resolved
  against directly cited code. Two cells are flagged for human confirmation rather than scored as
  Unknown — see below.

### Needs a human (2026-12-28)

1. **A spec correction is owed, and it is not an SDK's fault.**
   `openspec/specs/session-replay-network-timing/spec.md:22-29` describes posthog-kmp as it was at
   1.0.0. It should be rewritten for 1.5.0, which implements the Android path the paragraph says is
   missing. This is the same class of stale-spec-surface item as the `is-feature-enabled` .NET and
   Ruby bullets recorded below, and it is more misleading than those, because it tells a reader the
   capability is absent rather than showing an old signature.
2. **posthog-kmp's App Actions row is scored ➖ on a structural reading the spec does not state.**
   The capability's wrapper carve-out names Flutter and React Native and not KMP. KMP sits in the
   same position and was scored the same way, but unlike those two it has no early-setup path of its
   own to guarantee the native SDK is initialized before the system runs an action. If the intent is
   that KMP owes a real score, the row flips. See [posthog-kmp.md](posthog-kmp.md) row 71.

## Previous run (2026-12-21)

**Audited: posthog-node, posthog-java, posthog-flutter** — the full per-run cap of three.

**Why these three.** posthog-node and posthog-java were the joint-oldest files in the matrix at four
rotation weeks, both two rows short of the contract list, and both server SDKs that this cycle's
flag and lifecycle changes bind directly — the top of the queue the previous run wrote.
posthog-flutter was the third slot that run named: four weeks old, the lowest-scoring file after
posthog-kmp, and owing a real Session Replay Trigger Groups call through the native SDKs it wraps.
All three also needed the three new contract rows.

**Contract growth.** Every audited file moves 70 → 75 rows: the two rows they already owed (Session
Replay Trigger Groups, Flag Rules V2 Local Evaluation) plus the three new capabilities. Ten of those
fifteen new cells are ➖.

| SDK | Contract | Before | After | Why |
|---|---|---|---|---|
| posthog-node | Flag Rules V2 Local Evaluation | — | ✅ | **new row, and the matrix's first ✅ for it**: the `v=2` feed, the `flags_v2` cache field, a closed parser with a closed outcome union, the config version 2 attribution, dates in the project's timezone, and the contract 13.1.0 corpus replayed in process |
| posthog-node | Capture AI | 🟡 | ✅ | Client-level `privacyMode` is finally a real property (`client.ts:557,682`), closing the one gap; the learned event cap and content-removal-on-oversize are implemented too |
| posthog-node | Local Feature Flag Evaluator | 🟡 | ✅ | All three recorded gaps closed — unusable group keys, the quantified-group regex class, and the acceptance-asset item |
| posthog-node | Setup | ➖ | 🟡 | **not a regression**: #245 changed the spec's applicability from `client` to `both`, and node accepts no `superProperties` |
| posthog-node | Workload Identity / App Actions / Identity Resolution / Session Replay Trigger Groups | — | ➖ ×4 | **new rows**, all out of scope for a Node server SDK |
| posthog-java | Setup | ✅ | 🟡 | Same #245 applicability change; no `superProperties`, and no runtime `register()` to work around it |
| posthog-java | Flag Definition Loader | ✅ | 🟡 | #305's new timezone-retention requirement: the loader reads no top-level `timezone` and the cache provider does not round-trip one |
| posthog-java | Flag Rules V2 Local Evaluation | — | 🟡 | **new row**: unimplemented, abstaining correctly (no `v` parameter), same reading as go and dotnet |
| posthog-java | Local Feature Flag Evaluator | 🟡 | 🟡 | **two long-standing gaps closed on code** — experiment holdouts and the `early_exit` selector both ship. The group-aggregation gap remains, re-grounded on the rewritten spec text |
| posthog-java | App Actions / Identity Resolution / Session Replay Trigger Groups / Workload Identity | — | ➖ ×4 | **new rows**, all out of scope for a JVM server SDK |
| posthog-flutter | Tracing Headers | ❌ | ✅ | 6.6.0 ships `PostHogConfig.tracingHeaders` + `getTracingHeaders(Uri)` with dio/http adapters: opt-in allow-list, identity read at request time, fails open, omits the whole set when the distinct id can't be a header value. **The old note was measuring `traceparent`, which is a `MAY`** |
| posthog-flutter | Session Replay Trigger Groups | — | 🟡 | **new row**: no Dart surface by design; inherits the pinned native SDKs, whose flag leg still reports `$feature_flag_called` |
| posthog-flutter | App Actions | — | ➖ | **new row**: the spec says Flutter adds no wrapper of its own — but 6.6.0 does meet the one thing it asks of a wrapper, setting the native SDK up in a process that never shows UI |
| posthog-flutter | Identity Resolution / Flag Rules V2 Local Evaluation / Workload Identity | — | ➖ ×3 | **new rows**, all out of scope for a mobile client wrapper |

**Three ❌ → ✅ or ❌ removed, one of them a real feature landing.** posthog-flutter's Tracing Headers
is the only ❌ closed this run, and it closed because the SDK shipped the capability, not because the
scoring changed — though the note it replaces was also measuring the wrong header. The matrix's ❌
count falls by one.

**A pattern worth naming: four rows moved on spec text, not code.** posthog-node Setup, posthog-java
Setup, posthog-java Flag Definition Loader and posthog-flutter Setup all moved because
[#245](https://github.com/PostHog/sdk-specs/pull/245) widened `setup` to `both` and
[#305](https://github.com/PostHog/sdk-specs/pull/305) added timezone retention. **Every server and
wrapper SDK in the matrix owes the same two re-scores**, and none of the nine files not audited this
run has had them — see "Queued for next run".

**One correction owed to a file this run did not audit.** posthog-python's Flag Rules V2 Local
Evaluation was scored 🟡 on 2026-12-14 for a single divergence: it read dates in the project's
timezone where the then-merged spec said UTC. [#305](https://github.com/PostHog/sdk-specs/pull/305)
merged the next day and **reversed that requirement** — the spec now mandates the project's
timezone, which is what 8.17.0 already did. The row is very likely ✅, and posthog-node's new ✅ on
the same contract rests on the same behavior. This run deliberately did **not** flip python's cell:
confirming it needs a read of the python evaluator against the rewritten text, which belongs in
python's own slot. It is queued as the first item of the next run.

## Earlier run (2026-12-14)

**Three SDKs audited: posthog-android, posthog-ios and posthog-python** — the full per-run cap, and
the three the previous run queued, in the order it queued them. Two mobile clients and the reference
server SDK.

**Why these three (rotation priority 1 for all three).** Six spec changes merged to `main` since the
previous run, and every one of them binds one of these SDKs:

| Spec change | Merged | Binds |
|---|---|---|
| [#296](https://github.com/PostHog/sdk-specs/pull/296) `surveys`: skipped optional questions record no answer | 2026-12-07 | every SDK that owns a survey display lifecycle |
| [#286](https://github.com/PostHog/sdk-specs/pull/286) `session-replay-*`: report the linked flag and flag legs as called | 2026-12-08 | every replay-capable SDK |
| [#302](https://github.com/PostHog/sdk-specs/pull/302) `flag-rules-v2-local-evaluation` moves to contract 13.0.0 | 2026-12-08 | server SDKs that evaluate locally |
| [#309](https://github.com/PostHog/sdk-specs/pull/309) `flush`: server SDKs flush when the process exits on its own | 2026-12-10 | server SDKs — and the text cites posthog-python as a conforming implementation |
| [#312](https://github.com/PostHog/sdk-specs/pull/312) `surveys`, `session-replay-*`: **stop** survey and replay flag reads sending `$feature_flag_called` | 2026-12-12 | every replay- or survey-capable SDK |

android and ios were also the two SDKs owing a real **Session Replay Trigger Groups** reading — the
spec was written against an *unmerged* posthog-ios branch — and both were two rotation weeks old.
python was the staleness pick among the server SDKs and the SDK the previous run named as the
likeliest first adopter of Flag Rules V2.

**Base.** This run rebased the branch onto `main` (two commits replayed, one conflict in this file's
roll-up resolved in favour of the branch). No out-of-cycle compliance audit landed on `main` since
the previous run, so nothing had to be reconciled.

### Status changes (nine rows, six of them new)

| SDK | Contract | Before | After | Why |
|---|---|---|---|---|
| posthog-android | Flag Rules V2 Local Evaluation | — | ➖ | **new row**; `server` applicability, no local rule engine |
| posthog-android | Session Replay Trigger Groups | — | 🟡 | **new row**; V2 groups ship in full, the flag leg still reports `$feature_flag_called` |
| posthog-android | Session Replay Privacy | 🟡 | ✅ | Remote mobile masking landed ([#1008](https://github.com/PostHog/posthog-android/pull/1008)) |
| posthog-ios | Flag Rules V2 Local Evaluation | — | ➖ | **new row**; same reason |
| posthog-ios | Session Replay Trigger Groups | — | 🟡 | **new row**; same shape as android, including the `$snapshot` skip |
| posthog-ios | Capture AI | 🟡 | ✅ | Its only gap, the inherited `Set`/`NSSet` drop, is fixed ([#1095](https://github.com/PostHog/posthog-ios/pull/1095)) |
| posthog-ios | Surveys | ✅ | 🟡 | #312 now forbids the `$feature_flag_called` that eligibility reads outside the old prefix still send |
| posthog-python | Flag Rules V2 Local Evaluation | — | 🟡 | **new row, and the first non-➖ score for it anywhere**: implemented, with one divergence from merged spec text |
| posthog-python | Experiment Exposure | 🟡 | ✅ | A locally evaluated config version 2 read now carries a record, so it sends the exposure |

**Roll-up correction, not a status change.** The roll-up carried posthog-android as 43 ✅ · 15 🟡
and posthog-ios as 44 ✅ · 14 🟡, each one row ahead of its own per-SDK matrix table (42/16 and
43/15 respectively) since 2026-11-24. The tables are the authority. This run recounted every
headline directly from the tables and corrected both; **no cell was changed to make the numbers
agree**, and the before/after columns in the table above are stated against the corrected baseline.
That is why android's and ios's ✅ counts do not rise despite each gaining a ✅ this run.

Two more rows kept their status but changed content: **posthog-android Session Replay Ingestion
Controls** closed its before-send rename gap and opened the linked-flag one, and **posthog-ios
Session Replay Ingestion Controls** closed its `errorsWhileComputingFlags` re-arm gap and did the
same.

### Five of this run's gaps are one spec reversal, not five SDK regressions

[#312](https://github.com/PostHog/sdk-specs/pull/312) merged on 2026-12-12 — **two days before this
run** — and reverses the archived change `report-replay-linked-flag-as-called`. A replay or survey
flag read must now send no `$feature_flag_called`, because an SDK-internal read spends the per-value
dedupe slot and can expose users to an experiment the application never exposed them to
(PostHog/posthog-js#6138).

android and ios had both *just shipped the opposite*, because that is what the spec asked for when
the work was written: posthog-android [#1013](https://github.com/PostHog/posthog-android/pull/1013)
and [#1028](https://github.com/PostHog/posthog-android/pull/1028), posthog-ios
[#1140](https://github.com/PostHog/posthog-ios/pull/1140) and
[#1141](https://github.com/PostHog/posthog-ios/pull/1141). Five cells deviate as a result —
Session Replay Ingestion Controls and Session Replay Trigger Groups on both SDKs, plus Surveys on
ios — and all five close with one already-open PR per SDK:
[posthog-android#1061](https://github.com/PostHog/posthog-android/pull/1061) and
[posthog-ios#1203](https://github.com/PostHog/posthog-ios/pull/1203). **Reading the count without
that context overstates the mobile SDKs' drift.** The android Surveys cell carries the same gap but
was already 🟡 for other reasons.

### Trigger groups: the spec's own reference branch has shipped, and it holds up

`session-replay-trigger-groups` was written largely against posthog-ios's then-unmerged
`feat/replay-v2-trigger-groups`, citing it for the mobile screen leg, the remembered screen, the
`$snapshot` rule and the debug-property form. That branch shipped in ios 4.1.0, and android shipped
its own in 4.3.x. Both were read at released tags this run, and every mobile-specific requirement
the spec cited them for conforms — including the one the spec singled out, that a `$snapshot` event
satisfies no leg. ios enforces it in the replay integration's event hook; **android satisfies it a
different way**, because `enqueueEvent` routes a `$snapshot` to the replay queue and returns before
the replay handler is called at all, so the evaluator never sees one. That is worth recording:
android's evaluator has no name guard of its own, so the rule holds only as long as that routing
does.

### posthog-python is the first SDK to evaluate config version 2 flags locally

posthog-dotnet and posthog-go were both scored 🟡 on Flag Rules V2 for *abstaining* — not sending a
`v` parameter, which the spec explicitly permits. python does the opposite: it requests
`/flags/definitions?…&v=2` on every load, ships a 1,674-line closed parser and evaluator
(`posthog/_feature_flags_v2.py`), and keeps the config version 2 entries in the `flags_v2` cache
field the loader spec defines. That also closes its **Experiment Exposure** gap for free, because a
locally evaluated config version 2 read now produces the same record a remote one does.

Its one divergence is a date-handling question that **a human should resolve in the spec, not in the
SDK**: the merged text says dates without an offset are read in UTC, on the stated premise that the
feed does not carry the project's timezone. The feed now does, and python reads it — which makes its
local results *match* the flags service. [#305](https://github.com/PostHog/sdk-specs/pull/305) is
open and is exactly that change. See "Scope decisions needed".

### posthog-python's natural-exit flush is the reference the new `flush` rule describes

[#309](https://github.com/PostHog/sdk-specs/pull/309) cites python's `atexit` by name, and the code
meets all four SHALLs at 8.17.0: one 1-second deadline computed once in a module-level global so it
is shared across every live client rather than added up; every wait clamped to the remaining time
and consumers paused without joining in-flight requests; a final hook, so tearing workers down is
the permitted branch; and `@no_throw()` on every exit handler so the exit status is untouched. The
`flush` row stays 🟡 only on its older, unrelated drop-on-exhaustion gap.

### What this run deliberately did not do

- **posthog-ios Session Replay Privacy was not re-scored**, although
  [#1124](https://github.com/PostHog/posthog-ios/pull/1124) and
  [#1137](https://github.com/PostHog/posthog-ios/pull/1137) land remote mobile masking there, the
  same work that moved android's row to ✅. The ios row is 🟡 for a different, older reason
  (SwiftUI mask precedence), so closing the masking question would not move the cell this run; it is
  queued as a known-cheap read.
- **The android `posthog-server/` commits in the audited range were left to
  [posthog-java.md](posthog-java.md)**, which shares that monorepo. Six of the 63 commits are local
  evaluation work on that module, including condition-group ordering and device-id bucketing, and
  scoring them here would have put java's findings on android's page.
- **No row outside the spec delta and the changed-code set was re-derived** on any of the three
  SDKs. Carried rows say so in each file.

## Earlier run (2026-12-07)

**Three SDKs audited: posthog-dotnet, posthog-go and posthog-js** — the full per-run cap, and the
three the previous run queued, in the order it queued them. Two server SDKs and the browser SDK.

**Base and reconciliation.** This run rebased the branch onto `main`, which had advanced 31 commits
including an **out-of-cycle posthog-react-native 5.0.0 re-audit**
([#274](https://github.com/PostHog/sdk-specs/pull/274), 2026-12-03, fifteen rows at posthog-js
`10bb9d1e`, tag `posthog-react-native@5.0.0`). That audit was newer and better than this branch's
2026-11-23 react-native work, so **`main`'s file is kept as-is** and this run only backfilled the
seven server-scope rows it was missing (all ➖, none of which moves its ✅/🟡/❌ counts). Its
roll-up row below is that audit's, including the **posthog-ios Get Feature Flags 🟡→✅** it also
recorded. No audit content was discarded in either direction.

**The spec delta: 28 specs changed, one new capability.** Relative to this branch's previous base,
`openspec/specs/` gained **`flag-rules-v2-local-evaluation`**
([#244](https://github.com/PostHog/sdk-specs/pull/244)) — how a server SDK evaluates config version
2 flags from local definitions, an **opt-in** capability whose first requirement is that an SDK
which does not implement it must send no `v` parameter at all. The rest, by weight:

- **Emails, +838 lines** — attachments ([#280](https://github.com/PostHog/sdk-specs/pull/280)),
  scheduled and batch sends ([#255](https://github.com/PostHog/sdk-specs/pull/255)), the code form
  ([#191](https://github.com/PostHog/sdk-specs/pull/191)), and a message category added
  ([#204](https://github.com/PostHog/sdk-specs/pull/204)) and then retired
  ([#287](https://github.com/PostHog/sdk-specs/pull/287)) within the cycle.
- **Flags, nine changes** — an untyped property filter is unsupported
  ([#285](https://github.com/PostHog/sdk-specs/pull/285)), every filter in a condition is checked
  ([#234](https://github.com/PostHog/sdk-specs/pull/234)), device-bucketed conditions without a
  device id ([#289](https://github.com/PostHog/sdk-specs/pull/289)), a holdout without its identity
  ([#272](https://github.com/PostHog/sdk-specs/pull/272)), three group- and cohort-filter rules
  ([#265](https://github.com/PostHog/sdk-specs/pull/265),
  [#266](https://github.com/PostHog/sdk-specs/pull/266),
  [#267](https://github.com/PostHog/sdk-specs/pull/267)), and minimal flag-called events keeping
  ingestion and session properties ([#281](https://github.com/PostHog/sdk-specs/pull/281)).
- **Session replay privacy, +389 lines** — mobile project settings forcing text and image masking
  ([#247](https://github.com/PostHog/sdk-specs/pull/247)), with one requirement added purely to
  record that **browser masking precedence is unchanged**.
- **MCP Analytics, five changes** — host properties
  ([#268](https://github.com/PostHog/sdk-specs/pull/268)), round requests
  ([#288](https://github.com/PostHog/sdk-specs/pull/288)), virtual tools, Ruby and Rust added to the
  supported list ([#270](https://github.com/PostHog/sdk-specs/pull/270)), and a capture option that
  is off skipping the payload's work ([#293](https://github.com/PostHog/sdk-specs/pull/293)).
- Also: **surveys** (the local switch defaults to enabled, survey-targeting flag reads emit no usage
  event, appearance `fontFamily` — [#136](https://github.com/PostHog/sdk-specs/pull/136)),
  **capture-ai** oversize handling ([#276](https://github.com/PostHog/sdk-specs/pull/276),
  [#295](https://github.com/PostHog/sdk-specs/pull/295)), the **capture v1 client byte-target flush
  trigger** ([#271](https://github.com/PostHog/sdk-specs/pull/271)) and **bootstrap** flag
  properties ([#264](https://github.com/PostHog/sdk-specs/pull/264)).

**Selection.** Rules 1, 2 and 4 agree on all three, and all three were queued:

- **posthog-dotnet** — queued #1, displaced from the previous run. Three weeks stale, the matrix's
  largest ❌ count, and one of the two remaining real scoring calls on **Get Remote Config
  Payload**. Code moved: `362f459d` → `11b3f838`.
- **posthog-go** — queued #2 and the stalest pointer in the matrix at four weeks. The other real
  Get Remote Config Payload call, the last open **Is Feature Enabled** ❌, and named in the flag
  changes. Code moved: `2f949f18` → `e2b22ed2`.
- **posthog-js** — queued #3, and the right SDK to score **Session Replay Trigger Groups** first:
  the V2 trigger spec is written from the browser implementation. Three of the cycle's larger
  deltas land on it. Code moved: `6b5843e0` → `50475c91` (1.450.0 → 1.457.11, `@posthog/mcp`
  1.2.2 → 1.13.0).

### Status changes (six rows, four of them new)

| SDK | Contract | Was | Now | Why |
|---|---|---|---|---|
| posthog-dotnet | Is Feature Enabled | ❌ | ✅ | `FeatureFlagEvaluations.IsEnabled(key, defaultValue)` now takes the caller default, and a flag local evaluation could not resolve is kept out of the record map so it reaches the default rather than `false`. **The third ❌ to close on this contract; posthog-go is the last one** |
| posthog-dotnet | Get Feature Flags And Payloads | 🟡 | ✅ | `FeatureFlag.ParsePayloadOrNull` guards the payload decode, so one malformed payload no longer throws out of result construction and discards the whole bulk response |
| posthog-js | Session Replay Trigger Groups | — | ✅ | New row, and the first scoring of this capability anywhere. Version selection, the union across groups, per-group `sessionId + groupId` sampling, the lowest-activated-group minimum duration, group-filter scope and the global blocklist all match |
| posthog-dotnet | Get Remote Config Payload | — | 🟡 | New row, and **the best implementation of this capability scored so far**: dot segments refused, key percent-encoded, the second JSON parse correct, one request with no retry or caching. Only blank credentials slip through |
| posthog-go | Get Remote Config Payload | — | 🟡 | New row, and **the weakest**: the method returns `string` and unmarshals the body into a `string`, so there is no second parse and a body that is the payload itself fails outright. The request half, including the `RawPath` handling that keeps an escaped key one segment, is right |
| posthog-dotnet · posthog-go | Flag Rules V2 Local Evaluation | — | 🟡 | New rows. Neither implements the capability and **both abstain correctly** — no `v` parameter on the definitions request, which is exactly what the spec asks of an SDK without the evaluator |
| posthog-js | Get Remote Config Payload · Flag Rules V2 Local Evaluation | — | ➖ | New rows, both server-scope on a browser SDK |

**No row regressed**, on code or on new spec text, for the second run running.

### The .NET flag evaluator went from two gaps to one, and the one is five days old

posthog-dotnet's **Local Feature Flag Evaluator** was the run's most interesting near-miss. Both
gaps the matrix recorded against it are closed — experiment holdouts and local feature enrollment —
and so is **every other flag-evaluator requirement of the last two cycles**, each with a comment in
`LocalEvaluator.cs` citing the rule: per-condition aggregation, dependency evaluation in the
dependency's own context ([#246](https://github.com/PostHog/sdk-specs/pull/246)), the whole-condition
filter sweep ([#234](https://github.com/PostHog/sdk-specs/pull/234)), unsupported filter types,
the two group-filter rules, device-bucketed conditions without a device id
([#289](https://github.com/PostHog/sdk-specs/pull/289)), a holdout without its group key
([#272](https://github.com/PostHog/sdk-specs/pull/272)), and **known-absent property keys**
([#233](https://github.com/PostHog/sdk-specs/pull/233),
[#239](https://github.com/PostHog/sdk-specs/pull/239)) as a public option — which the previous run
found in **no** SDK at all. posthog-go has almost the same list, including the holdout gap that had
been open on it since 2026-09-28.

The row stays 🟡 on both, for the same single reason:
[#285](https://github.com/PostHog/sdk-specs/pull/285), merged 2026-12-02, moved a property filter
with an omitted, `null` or empty-string `type` out of the `person` row of the filter-type table and
into the unsupported row, because the flags service cannot parse such a filter and skips the whole
flag. **Both SDKs deliberately read it as a person filter** — .NET in
`FilterTypeJsonConverter.Read`, Go in `propertyFilterTypeError`'s `case "", "person", "group"`,
each with a comment explaining the old behavior. A stored definition that `/flags/definitions/`
serves without a `type` is therefore matched against the caller's person property of the same name,
and the SDK can resolve locally a flag the service resolves for nobody. It is a one-line change in
each, plus the knock-on clauses (inactive, enrollment, holdout, and dependencies on such a flag).

### Is Feature Enabled is down to one ❌, and it has been the matrix's most-failed hard `SHALL`

Five server SDKs failed this contract's caller-default requirement at once. php and ruby closed on
2026-11-30, **posthog-dotnet closes this run**, and **posthog-go is the last**. Its
`FeatureFlagEvaluations.IsEnabled(key)` and `IsEnabledWithOptions(key, IsEnabledOptions{…})` take no
default and return hardcoded `false` for a key with no record
(`feature_flag_evaluations.go:115-134`); `IsEnabledOptions` carries only `SendFeatureFlagEvents`.
The fix has now been made three different ways in three languages, and PHP's is the model: add the
default to the snapshot accessor, leave the deprecated facade alone, and amend the spec's surface
bullet to name the accessor.

**The spec's surface bullet for .NET is now stale the same way Ruby's is.**
`is-feature-enabled` still shows `await IsFeatureEnabledAsync(featureKey, distinctId, options?)` —
the deprecated facade, which takes no default — so a reader checking .NET against the contract
reads the wrong surface. See "Scope decisions needed".

### posthog-go is the first SDK to keep the ingestion inputs on a minimal flag-called event

[#281](https://github.com/PostHog/sdk-specs/pull/281) added a category to the minimal
`$feature_flag_called` allowlist this cycle: `$ip`, `$cookieless_mode`, `$raw_user_agent`, `$host`,
`$timezone` and `$cookieless_extra`, kept whenever the full event carries them and **without**
checking for cookieless mode. The consequences it names are concrete for a server SDK — ingestion
fills `$ip` from the capture request only when the event has none, so stripping a visitor `$ip`
gives the flag call the *server's* GeoIP location, and a cookieless event missing `$raw_user_agent`,
`$ip` or `$host` is dropped. posthog-go has all six, with the rationale transcribed into the comment
above them (`capture.go:252-296`). The spec's own note records that **posthog-python's reference
list does not have them**, so this is one place an SDK is ahead of the reference. posthog-dotnet has
none of them. Both SDKs correctly strip `$current_url` and the session-initial device properties,
which [#281](https://github.com/PostHog/sdk-specs/pull/281) requires of a server SDK; **both are
still missing the 10 session-attribution properties** from the earlier fix.

### Emails is the one capability where the SDKs are keeping pace with the spec

The largest delta of the cycle landed on a capability two of this run's SDKs already shipped, and
**both still pass**. posthog-dotnet's `src/PostHog/Emails/` and posthog-go's `emails*.go` each carry
attachments with the spec's limits, the 100-recipient batch route with per-recipient results,
Cloud-only scheduling with a confirmed `scheduled_at` and an explicit unconfirmed-schedule error,
`cc`/`bcc`/`tracking`/`sensitive` on the code form, and the **retired message category** handled
exactly as the requirement describes — kept as a deprecated input so old code still builds, never
sent, and refused before any request with `invalid_form`, the field `category`, and a message
pointing marketing email at a PostHog workflow. Go takes the carve-out the requirement reserves for
a language with no separate unset value: its `Category` zero value counts as unset.

### @posthog/mcp is now three-quarters of the way through its gap list

`@posthog/mcp` went 1.2.2 → 1.13.0 between audits and closed three of [n37]'s four gaps: the
**client conversation id table** (`extensions/client-conversation.ts`), **`$mcp_session_source`**
with a typed source union, and the **error message capture option** (`captureErrorMessages`).
`$mcp_input_required` landed too, and this cycle's **host properties** requirement
([#268](https://github.com/PostHog/sdk-specs/pull/268)) is met by the exact names the spec records
for this package, `eventProperties` and `resultProperties`. The one gap left is the **error
classifier and `$mcp_error_expected`**, so an expected failure such as a rate limit still counts as
a server error. posthog-go also has the full conversation id table now, which makes **three SDKs**
with it (js, ruby, go) — but go and ruby both still never emit `$mcp_interface`, which is
`required` on every event, while `@posthog/mcp` does. That is now a two-SDK shared gap rather than
an oversight in either.

### What this run deliberately did not do

It did not re-derive all 72 rows from scratch for any of the three. Each file's scope was: the rows
new to that file, plus every row this cycle's spec delta touches. Rows outside that set carry
forward from the previous audit and say so in their notes. For posthog-js specifically, the Session
Replay Trigger Groups ✅ was verified against the version-selection, union, sampling,
minimum-duration, group-filter, blocklist, first-flush and debug-property requirements; the
leg-level requirements of that 1,688-line spec were read for shape rather than case by case. Ten
SDKs were not audited at all this run and are listed in "Queued for next run".

## Earlier run (2026-11-30)

**Three SDKs audited: posthog-python, posthog-php and posthog-ruby.** All three are server SDKs, and
all three are at the full 71 rows now.

**First, a branch repair worth knowing about.** `main`'s history was rewritten into a single commit
between runs, so this branch and `main` no longer shared a merge base and `main` could not be merged
in. This run rebuilt the branch **on top of `main`**, reconciling `compliance/` file by file: `main`
carried **newer out-of-cycle work** for posthog-android (4.0.3, 2026-11-24), posthog-ios (4.0.5,
2026-11-24), posthog-flutter (6.0.0, 2026-11-24) and a **first audit of posthog-kmp** (1.0.0,
2026-11-23), all of which are kept as-is; this branch carried newer work for the other nine files
and for this index, which are kept. The PR's diff is now a clean `compliance/`-only change against
`main`. No audit content was discarded in either direction.

**The spec delta: 13 changes, one new capability.** Relative to this branch's previous base,
`openspec/specs/` gained `session-replay-trigger-groups` (the V2 replay trigger configuration — a
union of independently sampled groups, `client` scope) and changed eleven other specs. Four of them
land on the local flag evaluator and drove the selection:

- **Known-absent property keys** ([#233](https://github.com/PostHog/sdk-specs/pull/233)) — an
  explicit "these keys are absent" input so `is_not_set` and the negated operators resolve locally
  instead of falling back, with `person_property_keys_known_absent` /
  `group_property_keys_known_absent` on the remote fallback.
- **A known-absent key ignores the condition value**
  ([#239](https://github.com/PostHog/sdk-specs/pull/239)) — the flags service drops a listed key
  before matching, so `not_regex "["` matches and `gt "not-a-number"` does not, without compiling or
  parsing anything.
- **Unsupported property-filter types** ([#245](https://github.com/PostHog/sdk-specs/pull/245)) — a
  filter type the evaluator does not know, such as a cohort's `person_metadata` leaf, is
  inconclusive rather than matched against a same-named caller property. The proposal names
  posthog-python, posthog-php and posthog-ruby among the SDKs needing the change.
- **Dependencies evaluate in their own context**
  ([#246](https://github.com/PostHog/sdk-specs/pull/246)) — a referenced flag uses its own
  aggregation, property context and bucketing identifier, a `type: "group"` filter without an index
  inherits the condition's aggregation, and the flag-level "no group key means `false`" rule is
  replaced by a per-condition skip. Found while reviewing a posthog-ruby PR.

Alongside those: **project secret keys for evaluations**
([#254](https://github.com/PostHog/sdk-specs/pull/254)) and **experiment scorers**
([#256](https://github.com/PostHog/sdk-specs/pull/256)) across the three AI capabilities, four
**MCP Analytics** changes (the session resolver and in-tool custom events
[#227](https://github.com/PostHog/sdk-specs/pull/227), `flush()`
[#249](https://github.com/PostHog/sdk-specs/pull/249), a spec tidy, and client conversation ids for
other OpenAI clients, Claude and Cursor [#261](https://github.com/PostHog/sdk-specs/pull/261)),
**PHP's is-feature-enabled surface** ([#258](https://github.com/PostHog/sdk-specs/pull/258)), and
**fail-open tracing-header injection** ([#250](https://github.com/PostHog/sdk-specs/pull/250),
client scope, so it moves no row on a server SDK).

**Selection.** Rules 1, 2 and 4 agree on all three:

- **posthog-python** — the stalest pointer at four weeks, the only file still short of the full
  contract list (68 rows), and the SDK this cycle's delta touches most: it owns the reference surface
  for all three AI capabilities, one of three in-scope MCP packages, and a local evaluator named in
  #245. It was the previous run's queued #1.
- **posthog-php** — named directly by #258, which rewrote the `is-feature-enabled` PHP surface around
  a change posthog-php had already shipped, and named in #245. Three weeks stale.
- **posthog-ruby** — named in #245 and the SDK #246 was found in, owner of an MCP package that four
  of this cycle's changes land on, and three weeks stale.

**posthog-dotnet was the previous run's queued #2 and is displaced to next run.** Its queued
rationale — the Get Remote Config Payload row and
[#218](https://github.com/PostHog/sdk-specs/pull/218)'s exception capture sources — is unaffected by
this cycle's delta, .NET already conforms to #245, and it is the second-freshest pointer in the
matrix. php and ruby are both staler and both named by merged spec text. It is queued #1 for next
run.

**Code moved under all three**, so rule 2 holds independently: posthog-python `dca22075` →
`52d3076e` (8.1.x → 8.4.1), posthog-php `9c059270` → `0cb46803` (4.25.1 → 4.27.2), posthog-ruby
`c08fd1b9` → `bba243b2` (3.34.x → 3.36.0).

### Status changes (nine rows, six of them new)

| SDK | Contract | Was | Now | Why |
|---|---|---|---|---|
| posthog-php | Is Feature Enabled | ❌ | ✅ | posthog-php#324 put `$defaultValue` on `FeatureFlagEvaluations::isEnabled()`, and [#258](https://github.com/PostHog/sdk-specs/pull/258) made that the surface the spec names. The only ❌ on this contract to close so far |
| posthog-ruby | Is Feature Enabled | ❌ | ✅ | `FeatureFlagEvaluations#enabled?(key, default_value:)` now takes the caller default, and a failed record is kept out of the value map so it reaches the default rather than `false` |
| posthog-python | Experiment Exposure | — | 🟡 | New row. The remote path is the most complete implementation of this contract in the matrix; a **locally evaluated** split sends no exposure at all |
| posthog-python | Get Remote Config Payload | — | 🟡 | New row. Route, auth and the disabled/secret-key ordering are right; the key is interpolated unencoded, blank credentials are not treated as missing, and the second JSON parse is missing so the caller gets the payload's JSON *text* |
| posthog-php | Get Remote Config Payload | — | 🟡 | New row, and **the best implementation of this capability scored so far**: `rawurlencode`d key, `.`/`..` refused, empty 2xx body handled, double decode correct, no raising. Only blank credentials slip through |
| posthog-ruby | Get Remote Config Payload | — | 🟡 | New row, and the weakest of the four: no secret-key check at all, raw key interpolation, `:status` merged into the payload, no second decode, and the normal empty-body answer returns a fabricated error hash |
| posthog-python | Session Replay Trigger Groups | — | ➖ | New row; `client` scope |
| posthog-php | Session Replay Trigger Groups | — | ➖ | New row; `client` scope |
| posthog-ruby | Session Replay Trigger Groups | — | ➖ | New row; `client` scope |

**No row regressed on code this run**, and for the first time since the rotation started, **no row
was downgraded on new spec text either.** Every open finding below is either a new row or new detail
on a row that was already 🟡.

### Two ❌ rows closed, both on the same contract

`is-feature-enabled`'s caller-default requirement has been the matrix's most widely-failed hard
`SHALL` — five server SDKs failed it at once. Two closed this run, and they closed differently:

- **posthog-php** fixed the code and the spec followed. posthog-php#324 added the default to the
  snapshot accessor and *deliberately* left the deprecated `Client::isFeatureEnabled()` facade
  alone; #258 then rewrote the spec's PHP bullet around that choice and named `$defaultValue`'s
  placement in the normative requirement. That is the cleanest resolution shape available here, and
  it is worth copying.
- **posthog-ruby** fixed the code and the spec has not caught up. `FeatureFlagEvaluations#enabled?`
  now takes `default_value:`, with failed remote records kept out of the value map so they reach the
  default rather than collapsing to `false` — the requirement is met. But the spec's "Surface
  variants" bullet for Ruby still shows the deprecated `is_feature_enabled(key, distinct_id, …)`
  signature with no default, which is exactly the staleness #258 fixed for PHP. A reader checking
  Ruby against the contract reads the wrong surface. See "Scope decisions needed".

**Still open on this contract: posthog-go, posthog-dotnet** (both ❌, both with the same shape), and
posthog-node and posthog-python carry it as part of a 🟡 row.

### posthog-ruby is now the reference implementation of the MCP client conversation id table

The sharpest positive finding of the run. `lib/posthog/mcp/client_conversation.rb`, added in 3.36.0,
is the spec's six-row "Client conversation ids" table transcribed row for row and in order —
ChatGPT, other OpenAI clients, Codex, VS Code, Claude and Cursor — with the exact `User-Agent`
recognition patterns, the printable-ASCII and UUID value shapes (nil UUID excluded), first-match-wins
resolution, `"<key>:<value>"` session derivation, the raw value stripped from `$mcp_parameters` and
the host's callbacks, and handle-free status on ChatGPT alone. The three rows
[#261](https://github.com/PostHog/sdk-specs/pull/261) added landed four days before this audit.
3.36.0 also added `$mcp_session_source` on every event, and 3.35.3 closed the `flush()` gap the spec
itself records. **No other SDK in the matrix has the full table**; posthog-python has none of it. The
row stays 🟡 only because `$mcp_interface` — `required` on every event — is still never emitted.

### The known-absent input is unimplemented everywhere

Two of this cycle's four flag-evaluator changes ([#233](https://github.com/PostHog/sdk-specs/pull/233),
[#239](https://github.com/PostHog/sdk-specs/pull/239)) build on a known-absence input that **none of
the three SDKs audited has in any form** — `grep` for `known_absent` returns nothing in python, php
or ruby. That is not a surprise so soon after the spec landed, and it is recorded on each file rather
than treated as a regression. The contrast is useful though: the third change in the same family,
#245's unsupported-filter-type rule, is **implemented in all three** (posthog-python 8.2.8,
posthog-php 4.27.2, posthog-ruby 3.35.2) — the SDKs shipped it within days of the spec. The
difference is that #245 removes behavior and #233 adds an input, so the first could ship as a patch
and the second needs a public API decision.

### Every server SDK evaluates a flag dependency in the caller's context

[#246](https://github.com/PostHog/sdk-specs/pull/246)'s core rule — a referenced flag is evaluated
with **its own** aggregation, property context and bucketing identifier — is unmet in all three, in
the same place and for the same reason. posthog-python says so outright in a comment ("Group flags
should continue bucketing by the group key from the current evaluation context",
`feature_flags.py:440`); posthog-ruby re-enters the evaluator with the caller's `distinct_id` and
property map (`feature_flags.rb:1234`); posthog-php does the same (`FeatureFlag.php:1841`) but
mitigates the worst case with a targeted bail-out for a holdout-carrying dependency of a different
aggregation. The consequence is identical everywhere: a person-aggregated flag depending on a
group-aggregated flag reads person properties and hashes the distinct id for the group flag,
producing a local `true` the flags service answers `false`, with no remote fallback to correct it.
It is a small change in each SDK — resolve the dependency's own context before re-entering — and
posthog-php's existing per-condition aggregation handling is the closest model.

### What this run deliberately did not do

It did not re-derive all 71 rows from scratch for any of the three. Each file's scope was: the rows
new to that file, plus every row this cycle's spec delta touches. Rows outside that set carry forward
from the previous audit and say so in their notes. Ten SDKs were not audited at all this run and are
listed in "Queued for next run" below.

## Earlier run (2026-11-23)

**Three SDKs audited: posthog-react-native, posthog-node and posthog-java.** The base is this PR's own
branch, with `main` merged in first (`6968122` → `54f4457`, **25 commits touching
`openspec/specs/`**). No out-of-cycle compliance work landed on `main` this cycle beyond
[#232](https://github.com/PostHog/sdk-specs/pull/232)'s replay-off gap entries for five client SDKs,
which the merge brought in unchanged.

**Selection.** Rules 1, 2 and 3 all point at the same three, and they are the three the previous run
queued in this order:

- **posthog-react-native** — the last file short of the full contract list (64 rows), most rows last
  scored 2026-10-19, and named directly by two of this cycle's changes
  ([#152](https://github.com/PostHog/sdk-specs/pull/152),
  [#208](https://github.com/PostHog/sdk-specs/pull/208)).
- **posthog-node** — the one SDK that implements **Experiment Exposure**, so the only place that row
  can be scored rather than marked ➖, and the reference surface for the new **Get Remote Config
  Payload** capability.
- **posthog-java** — three weeks old, the last server SDK failing **Emails**, and the owner of five
  rows this cycle's flag changes land on.

**Rule 3 (pending initial audit) is empty.** Code moved under all three: posthog-js `6b5843e0` →
`ffdb355c` (react-native and node), posthog-android `8309f837` → `9441af0b` (java).

**One new capability, so every file gains a row.** [#220](https://github.com/PostHog/sdk-specs/pull/220)
added **Get Remote Config Payload** — a server-only read of one remote config flag's payload with a
secret key. It is scored 🟡 on both server SDKs audited this run and ➖ on react-native. The nine
SDKs not audited this run are at 69 of 70 rows until their next slot.

**The spec delta that drove the findings.** Flags took the bulk of it: a missing flag reports no value
([#202](https://github.com/PostHog/sdk-specs/pull/202)), flag definition identity on locally evaluated
flag-called events ([#168](https://github.com/PostHog/sdk-specs/pull/168)), the client-level flag event
default ([#153](https://github.com/PostHog/sdk-specs/pull/153)), a deferral subset for local regex
([#144](https://github.com/PostHog/sdk-specs/pull/144)), `early_exit` after an inconclusive group
([#230](https://github.com/PostHog/sdk-specs/pull/230)), what completing a manual definition refresh
means ([#229](https://github.com/PostHog/sdk-specs/pull/229)) and bounded missing-key probe
coordination ([#231](https://github.com/PostHog/sdk-specs/pull/231)). Alongside those: the key-scoped
`/api/messaging` paths ([#228](https://github.com/PostHog/sdk-specs/pull/228)), the `POSTHOG_PROJECT_TOKEN`
environment variable and React Native's `projectToken` adoption
([#214](https://github.com/PostHog/sdk-specs/pull/214),
[#152](https://github.com/PostHog/sdk-specs/pull/152)), synthesized stacks stopping at the application
call site ([#224](https://github.com/PostHog/sdk-specs/pull/224)), the person-properties dedup hash
([#208](https://github.com/PostHog/sdk-specs/pull/208)), two surveys changes
([#226](https://github.com/PostHog/sdk-specs/pull/226),
[#181](https://github.com/PostHog/sdk-specs/pull/181)), the consent event once per opt-in transition
([#183](https://github.com/PostHog/sdk-specs/pull/183)), optional W3C traceparent propagation
([#219](https://github.com/PostHog/sdk-specs/pull/219)) and the queue-depth key attaching only while
the queue is backed up ([#238](https://github.com/PostHog/sdk-specs/pull/238)).

### Status changes (four rows, three of them new)

| SDK | Contract | Was | Now | Why |
|---|---|---|---|---|
| posthog-react-native | Setup | 🟡 | ✅ | `PostHogProvider` now takes `projectToken`, with `apiKey` a deprecated alias that loses to it — the shape the spec prescribes, and [#152](https://github.com/PostHog/sdk-specs/pull/152) records the adoption |
| posthog-react-native | Set Person Properties | ✅ | 🟡 | [#208](https://github.com/PostHog/sdk-specs/pull/208): the dedup hash must not be checked or recorded for an update that does not surely process the person |
| posthog-node | Experiment Exposure | — | 🟡 | New row. The remote path is a close, careful match; a **locally evaluated** experiment split sends no exposure at all |
| posthog-node | Get Remote Config Payload | — | 🟡 | New row. Route, auth and decoding are right; the flag key is interpolated unencoded, blank credentials are not treated as missing, and a missing secret key throws |
| posthog-java | Get Remote Config Payload | — | 🟡 | New row, and the best implementation of this capability scored so far: it refuses `.`/`..`, percent-encodes the key and reports every failure as a warning. Only whitespace-only credentials slip through |
| posthog-java | Experiment Exposure | — | ➖ | Requests `/flags/?v=2` and its local evaluator carries no config version 2 attribution, so no such record ever reaches a read |

**No row regressed on code this run.** Every other finding below is new spec text landing on a row
that was already 🟡, or a new row.

### React Native's backfill closes, and one real improvement comes with it

React Native's six new rows are all ➖, so its ✅/🟡/❌ counts are unchanged by the backfill and its
headline percentage falls on denominator growth alone (45% → 41%). The substantive news is elsewhere:
the **survey wait period is now implemented** (`seenSurveyWaitPeriodInDays` was a commented-out line at
the last audit and is now enforced, with the last-seen date written on show, which is what
[#102](https://github.com/PostHog/sdk-specs/pull/102) asks for), and **`projectToken` landed on the
provider**, closing the one finding behind the Setup row. Both are code improvements between audits,
not scoring changes.

Two shared-core gaps the spec itself records were re-confirmed rather than discovered: a `""` flag
reads `enabled: true` through `getFeatureFlagResult`, and `$active_feature_flags` lists it. Both live
in `@posthog/core` and so hit react-native, browser and node together. `isFeatureEnabled` is **not**
affected — it coerces with `!!`, and `!!"" === false`.

### posthog-java reports a missing flag as the empty string

The crispest single finding of the run, and it is in the **shared** `posthog/` module, so it applies
to posthog-android as well: `captureFeatureFlagCalledEvent` sets
`props["$feature_flag_response"] = value ?: ""` (`PostHogStateless.kt:683`), and the per-flag getter
path reaches it with `null` for a key the SDK has no record of.
[#202](https://github.com/PostHog/sdk-specs/pull/202) names this exact value as the one rendering that
is **not** allowed, because `""` is the legacy rendering of an empty variant key, which reads as
*disabled* — so a missing flag and a deliberately-empty variant become indistinguishable in flag
analytics. One `?:` branch fixes it, and it closes a row on two pages.

### The two server SDKs split cleanly on the two newest flag requirements

Both were scored against the same two changes, and each passes the one the other fails:

- **Awaiting a manual definition refresh ([#229](https://github.com/PostHog/sdk-specs/pull/229)).**
  posthog-java's `loadFeatureFlagDefinitions()` blocks until the definitions it fetched are the ones
  local evaluation reads, and reports no outcome — which the requirement explicitly allows. posthog-node's
  `reloadFeatureFlags()` returns a promise that resolves after a failed refresh as well as a successful
  one; the spec names it as the known gap.
- **Bounded missing-key probe coordination ([#231](https://github.com/PostHog/sdk-specs/pull/231)).**
  posthog-java has the whole mechanism — bounded negative- and positive-knowledge stores cleared on a
  successful refresh, a generation counter, per-key in-flight probes and a bounded wait — and diverges
  only in applying the wait timeout **per probe** instead of one deadline per evaluation. posthog-node
  has none of it: a requested-but-absent key re-probes `/flags` on every call for the life of the process.

### What this run deliberately did not do

It did not re-derive all 70 rows from scratch for any of the three. Each file's scope was: the rows new
to that file, plus every row this cycle's spec delta touches, plus (for react-native) the rows the
plugin 3.0 re-audit left explicitly queued. Rows outside that set carry forward from the previous audit
and say so in their notes. Nine SDKs were not audited at all this run and are listed in "Queued for next
run" below.

## Earlier run (2026-11-16)

**Two SDKs fully audited — posthog-js and posthog-dotnet — plus a spec-delta check on posthog-ios.**
posthog-ios was selected as the third slot on the branch's own pointer (2026-10-08), but merging
`main` revealed an out-of-cycle **posthog-ios 4.0 audit** merged six days ago
([#187](https://github.com/PostHog/sdk-specs/pull/187)), at the 4.0 release branch, covering all 69
rows against specs through `752f899`. Re-auditing the shipped 3.97.2 branch on top of that would have
replaced newer, better work with older work, so this run kept `main`'s file and instead checked only
what `openspec/specs/` changed *after* that audit's baseline — three applicable changes, one of which
moves a row. The same applies to posthog-android, posthog-flutter and posthog-react-native, whose
out-of-cycle audits `main` also carries. **The third slot was effectively spent on reconciliation
rather than a third audit; posthog-react-native inherits it next run.**

**sdk-specs advanced from `e08cbc0` to `6968122`: 16 commits touching `openspec/specs/`, no new
capability.** The changes that drove this run's selection and findings:

- **Feature flags, four related changes.** *Empty variant reads as disabled*
  ([#193](https://github.com/PostHog/sdk-specs/pull/193)) — a flag whose value is `""` reads
  `enabled: false, variant: ""`, `is-feature-enabled` returns `false`, a result list keeps the entry
  as disabled, a payload-carrying listener drops it, and `$active_feature_flags` leaves it out.
  *Failed remote flag handling* ([#211](https://github.com/PostHog/sdk-specs/pull/211)) — a per-flag
  `failed: true` record is not an evaluated result, is excluded from bulk reads and payloads,
  must not overwrite a successful local decision, and produces `evaluation_failed` rather than
  `flag_missing` on `$feature_flag_called`, independently of `errorsWhileComputingFlags`.
  *Local feature enrollment* ([#178](https://github.com/PostHog/sdk-specs/pull/178)) — a new
  pre-targeting check on `$feature_enrollment/<key>` with its own inconclusive rules.
  *`$feature_flag_variant_key`* ([#203](https://github.com/PostHog/sdk-specs/pull/203)) — the config
  version 2 attribution property is renamed.
- **MCP Analytics, five changes** ([#185](https://github.com/PostHog/sdk-specs/pull/185),
  [#212](https://github.com/PostHog/sdk-specs/pull/212),
  [#184](https://github.com/PostHog/sdk-specs/pull/184),
  [#192](https://github.com/PostHog/sdk-specs/pull/192)) — `$mcp_session_source`, the
  `$mcp_error_status` derivation, the error classifier and `$mcp_error_expected`, and the error
  message capture option.
- **Capture** ([#215](https://github.com/PostHog/sdk-specs/pull/215)) — set-like and listed sequence
  property values serialize as arrays, with a per-runtime table; an SDK must not send them as `{}`,
  `null`, or a stringified container, and must not drop the property.
- **Opt In** ([#199](https://github.com/PostHog/sdk-specs/pull/199)) — deferred crash reports honour
  consent at crash time: a crash recorded while opted out is never sent, and a consented report found
  by an opted-out launch waits for opt-in rather than being discarded.
- **Session replay** ([#197](https://github.com/PostHog/sdk-specs/pull/197),
  [#139](https://github.com/PostHog/sdk-specs/pull/139)) — wireframe recording and the
  `screenshotMode` / `screenshot` options are removed from the privacy and debug-property contracts
  on the basis that posthog-ios 4.0 and posthog-android 4.0 dropped them.
- Also: **Remote Config** ([#198](https://github.com/PostHog/sdk-specs/pull/198)) adds `quotaLimited`
  to the wire-field table, **Tracing Headers** ([#116](https://github.com/PostHog/sdk-specs/pull/116))
  adds an off-by-default posthog-js cookie fallback for server SDKs, and **Exception Event Metadata**
  ([#205](https://github.com/PostHog/sdk-specs/pull/205)) fixes the handled state for job retries.

**Selection.** Rules 1, 2 and 4 converge on the two SDKs audited in full:

- **Rule 4 (staleness backstop).** posthog-js and posthog-dotnet were the two oldest pointers at
  **6 weeks**, and after the out-of-cycle audits `main` carries they are the only two that were
  outside the ~4-week window at all.
- **Rule 1 (spec-affected).** posthog-js owns `@posthog/mcp`, which five of this cycle's commits land
  on; posthog-dotnet was the one SDK whose outstanding backfill contained a real ❌/✅ call.
- **Rule 3 is empty** — no SDK is pending an initial audit — and **rule 2** applies to both:
  posthog-js `6538babc`→`6b5843e0` (1.450.0, `@posthog/mcp` 1.2.2), posthog-dotnet
  `ae4d019c`→`362f459d`. posthog-ios was checked at the 4.0 branch tip `4c944806`.

**What this run deliberately did not do.** It did not re-derive all 69 rows from scratch for any of
the three. Each file's scope was: every row this cycle's spec delta touches, plus the five rows new
to that file. Rows outside that set carry forward from the previous audit and say so in their notes.

### posthog-dotnet ships Emails, and the last real backfill question in the matrix closes ✅

Emails was the one row left anywhere in the matrix where the 64→69 backfill was a genuine ❌/✅ call
rather than five mechanical ➖ rows. `src/PostHog/Emails/` did not exist at the October audit and is
now a complete implementation — the flattened `{"template_id", "to", "message_data", "distinct_id"}`
body, the five Cloud app hosts, the spec's full status-to-error-name table including the `409`/`422`
idempotency split, attachments, and one idempotency key held across retries. Four server SDKs have
now shipped this capability in two cycles (php, ruby, go, dotnet); posthog-java remains the one
server SDK scoring ❌ on it.

### posthog-ios: one row moves, on a rule that is four days old

The spec-delta check found three applicable changes since the 4.0 audit's `752f899` baseline. Two are
already met — failed remote flag handling
([#211](https://github.com/PostHog/sdk-specs/pull/211)) and the optional replay debug bundle's
custom-event rule ([#139](https://github.com/PostHog/sdk-specs/pull/139)). The third moves **Capture
✅→🟡**: [#215](https://github.com/PostHog/sdk-specs/pull/215) requires `Set`/`NSSet` property values
to serialize as arrays and says an SDK must not drop the property, and `sanitizeInvalidValue`
converts only `URL`, `Date`, dictionaries and arrays, so a set falls through to the drop path. The
4.0 `NSNull` work reworked the same two functions without adding a set branch. One `if let set = value as? NSSet`
fixes it. See [posthog-ios.md](posthog-ios.md)'s "Spec-delta check (2026-11-16)".

Worth recording while the file is open: the 4.0 audit on `main` found posthog-ios meeting
[#199](https://github.com/PostHog/sdk-specs/pull/199)'s deferred-crash consent rule in full, which
this run independently re-confirmed against the shipped 3.x branch — `optOut()` marks the crash
context rather than trying to tear down a handler it cannot remove, a launch that starts opted out
installs no integrations and so neither reads nor purges a consented report, and `optIn()` delivers
it. It is the one requirement this cycle that an SDK implements the hard way.

### The empty-variant rule splits the SDKs cleanly, and not where you would guess

[#193](https://github.com/PostHog/sdk-specs/pull/193) records a known gap in "posthog-js core and
react-native". The browser package is **not** affected: it builds its result with `enabled: !!flagValue`
and filters `$active_feature_flags` and listener payloads on truthiness, so `""` reads disabled
everywhere — all four of the rule's clauses pass on fresh evidence. posthog-dotnet and posthog-ios
posthog-dotnet fails it, for a one-line reason: `IsEnabled = value.IsString ? value.StringValue is not null : value.Value`,
so an empty variant reads enabled, and `is-feature-enabled` inherits it through the implicit `bool`
operator. Two rows, one shared fix. posthog-ios 3.97.2 had the same defect in the same shape; **4.0
already fixes it**, per the audit `main` carries — which is a useful datapoint for
posthog-react-native, the remaining SDK the spec names.

### @posthog/mcp closed last cycle's gap and opened three new ones

The previous audit's headline finding on posthog-js — unknown tool names being misreported as failed
`$mcp_tool_call`s, inflating the server's own error rate — is **fixed**: `$mcp_unknown_tool` is
emitted on both instrumentation paths. `$mcp_error_status` is implemented to the letter of
[#212](https://github.com/PostHog/sdk-specs/pull/212), cause-chain walk and all, and the
[#194](https://github.com/PostHog/sdk-specs/pull/194) redaction reversal needs no change. What is
missing is this cycle's new surface: client conversation ids from a tool call's `_meta` (rule 1 of
"Session identity", which outranks the SDK's own handle — ChatGPT, Codex and VS Code all fall
through today), `$mcp_session_source`, and the error classifier with `$mcp_error_expected`, plus the
error message capture option. All four are additive. The row stays 🟡.

### Two things a human should look at

1. **"Last audited" no longer means the same thing in every row.** Three files are now audited
   against unreleased release branches — posthog-ios 4.0, posthog-android 4.0, posthog-flutter 6.0 —
   because several contracts (notably the
   [#197](https://github.com/PostHog/sdk-specs/pull/197) wireframe removal) were written for those
   majors and no longer describe the shipped 3.x/5.x code. That is defensible, and this run kept
   those audits, but it means the matrix mixes "what ships today" with "what the next major will
   ship", and a reader cannot tell which from the roll-up alone. Raised as scope item 7 below.
2. **Nothing resolved to ❓, for the third run running.** Every cell this run touched resolved
   against directly cited code.

## Roll-up

| SDK | Overall | ✅ | 🟡 | ❌ | ➖ | ❓ | Last audited | Open gaps | File |
|---|---|---|---|---|---|---|---|---|---|
| posthog-android | 43/72 fully compliant (60%) | 43 | 16 | 1 | 12 | 0 | **2026-12-14 · `c76d7c52`** (tag `android-v4.3.4`; targeted re-audit — see file header) | 17 | [posthog-android.md](posthog-android.md) |
| posthog-ios | 43/72 fully compliant (60%) | 43 | 16 | 1 | 12 | 0 | **2026-12-14 · `0636edc3`** (tag `4.5.5`; targeted re-audit — see file header) | 17 | [posthog-ios.md](posthog-ios.md) |
| posthog-js | 27/72 fully compliant (38%; 12 contracts N/A on a browser SDK) | 27 | 21 | 12 | 12 | 0 | 2026-12-07 · `50475c91` (targeted re-audit — see file header) | 33 | [posthog-js.md](posthog-js.md) |
| posthog-react-native | 36/76 fully compliant (47%) | 36 | 24 | 2 | 14 | 0 | **2026-12-28 · `282e325`** (5.6.2 + plugin 3.2.0; targeted re-audit — see file header); earlier rows 2026-12-03 · `10bb9d1e`, 2026-11-10 · `210bf35d8`, 2026-10-19 · `3ddaa654` | 26 | [posthog-react-native.md](posthog-react-native.md) |
| posthog-flutter | 20/75 fully compliant (27%) | 20 | 35 | 3 | 17 | 0 | **2026-12-21 · `58cf4a61`** (6.6.0; targeted re-audit — see file header) | 38 | [posthog-flutter.md](posthog-flutter.md) |
| posthog-kmp | 15/76 fully compliant (20%) | 15 | 38 | 8 | 15 | 0 | **2026-12-28 · `1663e03`** (1.5.0; targeted re-audit of 8 rows — the other 68 carry forward from tag `1.0.0`, 2026-11-23 · `0a88aa74`) | 46 | [posthog-kmp.md](posthog-kmp.md) |
| posthog-python | 18/72 fully compliant (25%; 31 contracts N/A on a server SDK) | 18 | 18 | 5 | 31 | 0 | **2026-12-14 · `a9d7ff3e`** (tag `posthog-v8.17.0`; targeted re-audit — see file header) | 23 | [posthog-python.md](posthog-python.md) |
| posthog-node | 14/75 fully compliant (19%; 35 contracts N/A on a server SDK) | 14 | 22 | 4 | 35 | 0 | **2026-12-21 · `8d484afb`** (posthog-js monorepo; targeted re-audit — see file header) | 26 | [posthog-node.md](posthog-node.md) |
| posthog-php | 12/71 fully compliant (17%; 39 contracts N/A on a server SDK) | 12 | 13 | 7 | 39 | 0 | 2026-11-30 · `0cb46803` (targeted re-audit — see file header) | 20 | [posthog-php.md](posthog-php.md) |
| posthog-ruby | 12/76 fully compliant (16%; 42 contracts N/A on a server SDK) | 12 | 16 | 6 | 42 | 0 | **2026-12-28 · `24d9cb3`** (3.51.3; targeted re-audit — see file header) | 22 | [posthog-ruby.md](posthog-ruby.md) |
| posthog-go | 9/72 fully compliant (13%; 38 contracts N/A on a server SDK) | 9 | 16 | 9 | 38 | 0 | 2026-12-07 · `e2b22ed2` (targeted re-audit — see file header) | 25 | [posthog-go.md](posthog-go.md) |
| posthog-java | 10/75 fully compliant (13%; 38 contracts N/A on a server SDK) | 10 | 18 | 9 | 38 | 0 | **2026-12-21 · `802a7466`** (posthog-android monorepo, `posthog-server/`; targeted re-audit — see file header) | 27 | [posthog-java.md](posthog-java.md) |
| posthog-dotnet | 8/72 fully compliant (11%; 35 contracts N/A on a server SDK) | 8 | 20 | 9 | 35 | 0 | 2026-12-07 · `11b3f838` (targeted re-audit — see file header) | 29 | [posthog-dotnet.md](posthog-dotnet.md) |

**Denominators differ, and that is the point of the "Last audited" column.** A file is out of 76
only if it was audited after Session Replay Network Timing merged on 2026-12-24; out of 75 if it was
audited after App Actions merged on 2026-12-18; out of 72 if after Flag Rules V2 Local Evaluation
merged on 2026-12-05; out of 71 if after Session Replay Trigger Groups. The files out of 70, 71 or 72 are not missing a finding; they are waiting for their rotation
slot to score rows that are mostly mechanical ➖. The roll-up is sorted client SDKs first, then
server SDKs, each by rotation freshness. **Percentages that fall because the denominator grew are
not regressions**: posthog-flutter's headline moves 29% → 27% while it gains a ✅ and loses a ❌,
purely because five rows were added to it this run. The per-SDK files mark which direction each row
moved and why.

**2026-09-28 contract correction (retained):** posthog-js n31 is withdrawn: custom network callbacks
intentionally replace default body-content scrubbing after mandatory header/path/size cleaning. That
correction was re-verified this run against the merged
PR [#79](https://github.com/PostHog/sdk-specs/pull/79) text on fresh evidence, and the ✅ stands; see
[posthog-js.md#n31](posthog-js.md#n31).

**Out-of-cycle audits merged to `main`, and how this run reconciled them.** Eight audits outside the
weekly rotation have landed on `main` while this branch was open, and this run kept every one. The
first four, 2026-11-05 → 2026-11-10: **posthog-ios 4.0**
([#187](https://github.com/PostHog/sdk-specs/pull/187)), **posthog-flutter 6.0**
([#200](https://github.com/PostHog/sdk-specs/pull/200)), **posthog-android**
([#186](https://github.com/PostHog/sdk-specs/pull/186)) and **posthog-react-native**
([#201](https://github.com/PostHog/sdk-specs/pull/201)). Four more landed 2026-11-23 → 2026-11-24
and are new to this branch: **posthog-kmp 1.0.0** (a first audit, all 70 rows),
**posthog-android 4.0.3**, **posthog-ios 4.0.5** and **posthog-flutter 6.0.0** — each re-audited at
a *released* artifact rather than a release branch, which is what retired scope item 7. Those four
files are `main`'s as-is; the other nine `compliance/` files are this branch's. Their roll-up rows,
gap entries and per-SDK files are those audits', not the rotation's, and the rotation pointers they
replaced are superseded.

**Row-count note (superseded 2026-11-30):** the 2026-11-23 run left nine files one row short of 70
and posthog-python two short. posthog-python's backfill closed this run; the current picture is the
71-contract one described at the top of this file and in "Queued for next run".

**Reading the 2026-11-23 numbers.** No SDK regressed on code. posthog-react-native's headline falls
45% → 41% purely because its denominator grew by six ➖ rows; its ✅/🟡/❌ counts are unchanged, and two
of its rows improved on code between audits (the survey wait period, and `projectToken` on the
provider, which moves Setup 🟡 → ✅ against the one row that moved the other way). posthog-node gains
two 🟡 rows and posthog-java one 🟡 and one ➖, all of them new rows rather than regressions.

**Reading the 2026-11-16 numbers.** No SDK regressed on code that run; the one status change that is not
a brand-new row comes from new spec text. **posthog-dotnet** went 5 ✅ → 6 ✅ on Emails, a
capability it did not ship at the previous audit; its headline moves 8%→9% only because the
denominator grew by five at the same time (34 of its 69 rows are ➖ on a server SDK, so the
applicable-only reading is 6 / 35 = 17%). **posthog-js** keeps its ✅/🟡/❌ counts exactly — all five
new rows are ➖ — so its headline falls on denominator growth alone (41%→38%) without losing a
passing row; what moved there is inside the MCP Analytics note, which closed its largest gap and
gained three smaller ones. **posthog-ios** loses one ✅ (44→43) on the spec-delta check's
`Set`/`NSSet` finding — the only ✅→🟡 move in the matrix this run. Percentages that move because the
denominator grew are not regressions; the per-SDK files mark which direction each row moved and why. Earlier runs' notes on the other nine
SDKs still stand.

"Overall" for posthog-python, posthog-node, posthog-php, posthog-ruby, posthog-go, posthog-java,
and posthog-dotnet is computed against the contracts actually applicable to a server SDK
(posthog-python: 17 Pass / 38 applicable = 45%; posthog-node: 11 Pass / 36 applicable = 31%;
posthog-php: 11 Pass / 30 applicable = 37%; posthog-ruby: 9 Pass / 30 applicable = 30%;
posthog-go: 8 Pass / 31 applicable = 26%; posthog-java: 12 Pass / 35 applicable = 34%;
posthog-dotnet: 6 Pass / 35 applicable = 17%); shown above as raw Pass/(64, 68 or 69) for
comparability with client SDKs, which see N/A far less often. posthog-js's 26/69 is likewise 26 Pass
/ 59 applicable = 44%, since Capture AI, Evaluate Flags and the four server-scope add-on contracts
are ➖ on a browser SDK; posthog-ios's 43/69 is 43 Pass / 59 applicable = 73%. **posthog-node
note:** the standalone `PostHog/posthog-node` repo has been archived/redirected — its code now lives
at `packages/node` + `packages/core` inside the `posthog-js` monorepo, so its audited commit is a
`posthog-js` SHA. **posthog-react-native note:** likewise archived and folded into the same
`posthog-js` monorepo at `packages/react-native` + `packages/react-native-plugin`, so it too is
audited at a `posthog-js` SHA — now `3ddaa654`, 802 commits on from its previous `e1efa57` pointer.
Unlike posthog-node it extends the full client-side `PostHogCore` base, so it is scored like a
client SDK (raw Pass/64), not given the server-SDK applicable-only treatment. **posthog-flutter
note:** no longer a pure wrapper — it now ships its own Dart core driving a Windows/Linux desktop
platform, alongside the native method-channel path on iOS/Android/macOS and `window.posthog` on web.
Rows are scored across all three paths; see the file header. **posthog-java note:**
the standalone `PostHog/posthog-java` repo is also archived; its README redirects to a new home at
`PostHog/posthog-android`'s `posthog-server/` subdirectory (package `com.posthog.server`,
Kotlin/JVM), which is what that audit evaluated — its audited commit (`8659a7b4`) is a
`posthog-android` SHA — `8309f837` as of this run. The two SDKs no longer share an audited commit:
posthog-android sits at `c5e788bd` (2026-10-19) and posthog-java at `8309f837` (2026-11-02). Several
of java's findings are in the shared `posthog/` core module and therefore apply to both — the
Exception Event Metadata envelope and the `aliasStateless()` validation gap in particular — so fixes
there close rows on two pages at once.

## Global open gaps (Fail before Partial, by SDK)

### ❌ Fail

| SDK | Contract | Backwards-compat verdict | Note |
|---|---|---|---|
| posthog-js | Exception Steps | Backward-compatible | Buffer is incorrectly cleared on every capture, contradicting the spec's explicit persist-across-captures scenario — [posthog-js.md#n3](posthog-js.md) |
| posthog-js | Flush | Backward-compatible | No public `flush()` on the browser client at all — [posthog-js.md#n4](posthog-js.md) |
| posthog-js | Get Anonymous ID | Backward-compatible | No `getAnonymousId()`; anon id is fused into `distinct_id` — [posthog-js.md#n5](posthog-js.md) |
| posthog-js | Get Feature Flags | Backward-compatible | No flat `Record<string, value>` getter, only array-shaped `getAllFeatureFlags()` — [posthog-js.md#n7](posthog-js.md) |
| posthog-js | Get Feature Flags And Payloads | Backward-compatible | No such method under any name — [posthog-js.md#n8](posthog-js.md) |
| posthog-js | Group | Backward-compatible | No `_requirePersonProcessing`/opt-out guard at all, unlike every structurally similar method — [posthog-js.md#n10](posthog-js.md) |
| posthog-js | Group Identify | Backward-compatible | No standalone `groupIdentify()`; only reachable via unguarded `group()` — [posthog-js.md#n11](posthog-js.md) |
| posthog-js | Screen | Backward-compatible | No `screen()` API/`$screen` event; `$pageview` is a weaker analogue — [posthog-js.md#n15](posthog-js.md) |
| posthog-js | Before Send Hook | Backward-compatible | No try/catch around the hook call at all; a throwing hook crashes `capture()` — [posthog-js.md#n20](posthog-js.md) |
| posthog-js | Event Batcher | Needs deprecation path | **Widened 2026-12-07** — still no count-based `flushAt`, `maxBatchSize` or 413 handling in the browser queue, and [#271](https://github.com/PostHog/sdk-specs/pull/271)'s new capture v1 client byte-target flush trigger is absent too. The interval remains the only trigger. One fix in `RequestQueue` closes all of it — [posthog-js.md#n22](posthog-js.md) |
| posthog-js | HTTP Client | Backward-compatible | Zero retry mechanism for the flags-endpoint request (no partial retry logic exists either) — [posthog-js.md#n24](posthog-js.md) |
| posthog-js | Traces | Backward-compatible | No OTLP span/traces implementation anywhere — [posthog-js.md#n34](posthog-js.md) |
| posthog-python | Logs | Backward-compatible | No `/i/v1/logs` OTLP pipeline — [posthog-python.md#n1](posthog-python.md) |
| posthog-python | Set/Reset Person/Group Properties For Flags (×4) | Backward-compatible | No persistent property-override cache, despite `@both`-tagged acceptance scenarios — [posthog-python.md#n10](posthog-python.md) |
| posthog-node | Set/Reset Person/Group Properties For Flags (×4) | Backward-compatible | Zero implementation; methods exist only on the client-only base class node doesn't extend — [posthog-node.md#n15](posthog-node.md) |
| posthog-php | Exception Event Metadata | Needs deprecation path | No `exception_id`/`parent_id` linkage, `handled: true` hardcoded on every entry including causes, no `synthetic`, no `$exception_level`, non-canonical `php_exception_handler`-style `$exception_source` — [posthog-php.md#n5](posthog-php.md) |
| posthog-php | Logs | Backward-compatible | No `/i/v1/logs` OTLP pipeline — [posthog-php.md#n13](posthog-php.md) |
| posthog-php | Set/Reset Person/Group Properties For Flags (×4) | Backward-compatible | No persistent property-override store at all; only per-call kwargs — [posthog-php.md#n14](posthog-php.md) |
| posthog-php | Traces | Backward-compatible | No OTLP `/i/v1/traces` pipeline — [posthog-php.md#n16](posthog-php.md) |
| posthog-ruby | Get Feature Flags And Payloads | Needs deprecation path | **Narrowed 2026-12-28.** The bulk map is now the SDK's **only** unvalidated payload path: the single-flag getter and the result shape were fixed in 3.4x, so a malformed payload reads as absent through them and as a raw string through this one — [posthog-ruby.md#n12](posthog-ruby.md) |
| posthog-ruby | Exception Event Metadata | Mixed (see note) | Linkage/chaining/50-cap are correct, but nested entries inherit the outermost `handled`, `synthetic` and `$exception_level` are absent, and caller properties override SDK-owned `$exception_list` — [posthog-ruby.md#n6](posthog-ruby.md) |
| posthog-ruby | Set/Reset Person/Group Properties For Flags (×4) | Backward-compatible | No persistent property-override store; only per-call kwargs — [posthog-ruby.md#n17](posthog-ruby.md) |
| posthog-go | Is Feature Enabled | Backward-compatible | **The last ❌ on this contract.** Re-confirmed 2026-12-07 at `e2b22ed2`: neither `IsFeatureEnabled`/`GetFeatureFlag` nor `FeatureFlagEvaluations.IsEnabled`/`IsEnabledWithOptions` accepts a caller default; every miss collapses to hardcoded `false`, and `IsEnabledOptions` carries only `SendFeatureFlagEvents`. php's fix is the model — [posthog-go.md#n14](posthog-go.md) |
| posthog-go | Logs | Backward-compatible | No `/i/v1/logs` OTLP pipeline anywhere — [posthog-go.md#n16](posthog-go.md) |
| posthog-go | Set/Reset Person/Group Properties For Flags (×4) | Backward-compatible | No persistent property-override store; only per-call struct fields — [posthog-go.md#n18](posthog-go.md) |
| posthog-go | Traces | Backward-compatible | No OTLP `/i/v1/traces` pipeline anywhere — [posthog-go.md#n20](posthog-go.md) |
| posthog-go | Exception Event Metadata | Backward-compatible | **New this run** — `ExceptionMechanism` carries only `handled`/`synthetic`; no `exception_id`/`parent_id` linkage, no `$exception_source`, no `$exception_level` on the core capture path — [posthog-go.md#n6](posthog-go.md) |
| posthog-go | Get Feature Flag Payload | Backward-compatible | **Downgraded from ✅ this run on new spec text** — returns the raw malformed payload string with nothing logged; the only `json.Unmarshal` is an opt-in typed helper — [posthog-go.md#n10](posthog-go.md) |
| posthog-dotnet | Exception Event Metadata | Backward-compatible | **New this run** — the whole `mechanism` object is a fixed literal (`source: ""`, `synthetic: false`, `handled: true`) emitted identically for every entry: two forbidden unknown-placeholders, `handled` copied onto every nested entry, and no linkage fields — [posthog-dotnet.md#n8](posthog-dotnet.md) |
| posthog-java | Alias | Backward-compatible | `aliasStateless()` has no blank-check on `distinctId`/`alias`, unlike `identify()` seven lines away — [posthog-java.md#n1](posthog-java.md) |
| posthog-java | Exception Event Metadata | **Needs deprecation path** (partly backward-compatible) | Four rules broken at once in shared core: `synthetic` hardcoded `false`, no `mechanism.source`, `exception_id` omitted on single-entry lists, `handled` copied onto every cause. Fixing it also closes the matching posthog-android row — [posthog-java.md#n29](posthog-java.md) |
| posthog-java | Emails | Backward-compatible | Not implemented; the Emails spec applies to server SDKs unconditionally — [posthog-java.md#n28](posthog-java.md) |
| posthog-java | Traces | Backward-compatible | No `/i/v1/traces` pipeline. Its `otel/` package enriches the application's own OpenTelemetry spans and is a different capability; the previous ➖ rested on "no SDK implements this yet", which python and node have since made false — [posthog-java.md#n26](posthog-java.md) |
| posthog-java | Logs | Backward-compatible | No `/i/v1/logs` OTLP pipeline in `posthog-server` — [posthog-java.md#n19](posthog-java.md) |
| posthog-java | Set/Reset Person/Group Properties For Flags (×4) | Backward-compatible | No persistent property-override store despite `@both`-tagged acceptance scenarios — [posthog-java.md#n20](posthog-java.md) |
| posthog-android | Traces | Backward-compatible | No OTLP traces/spans implementation — [posthog-android.md#n23](posthog-android.md#n23) |
| posthog-ios | Traces | Backward-compatible | No OTLP span/traces implementation anywhere — [posthog-ios.md#n2](posthog-ios.md) |
| posthog-flutter | Get Anonymous ID | Backward-compatible | Method still doesn't exist in the Dart API at all — [posthog-flutter.md#n12](posthog-flutter.md#n12) |
| posthog-flutter | Exception Event Metadata | Needs deprecation path | **New this run** — no `exception_id`/`parent_id` linkage at all, causes inherit the outermost `handled`, `$exception_level` hardcoded, caller property bag overrides SDK-owned keys, and the chain caps at 10 where the spec says 50 — [posthog-flutter.md#n9](posthog-flutter.md#n9) |
| posthog-flutter | Traces | Backward-compatible | No implementation; net-new, pre-GA — [posthog-flutter.md#n36](posthog-flutter.md#n36) |
| posthog-react-native | Is Opt Out | Backward-compatible | No callable `isOptOut()`; only the `optedOut` getter property, unlike every other audited client SDK. Re-confirmed 2026-10-19 and again 2026-12-28 at 5.6.2 — [posthog-react-native.md#n17](posthog-react-native.md#n17) |
| posthog-react-native | Session Replay Debug Properties | Backward-compatible | **Plugin 3.0 re-audit (2026-11-10), upgraded from ❌** — tiers, the 30 s window, `screenshot` capture mode and the minimal `$feature_flag_called` strip conform; the SDK-computed keys overwrite registered and caller values, against the client precedence rule — [posthog-react-native.md#n24](posthog-react-native.md#n24) |
| posthog-react-native | Traces | Backward-compatible | Still unwired — but `packages/core/src/traces/` and `_sendTracesBatch` now exist on the very base class RN extends, so this is wiring, not new subsystem work — [posthog-react-native.md#n31](posthog-react-native.md#n31) |

**A third ❌ closed on 2026-12-07, again Is Feature Enabled.** posthog-dotnet's entry has been
removed from this table, joining posthog-php's and posthog-ruby's, which closed on 2026-11-30. Each
SDK's canonical snapshot accessor now takes the caller-supplied boolean default. **posthog-go is
the one SDK still failing it.** **No new ❌ was added this run** — the seven rows new to the three
audited files came in ✅, 🟡 or ➖, and no row regressed. posthog-dotnet's Get Feature Flag Payload
❌ is half closed, as its entry now records. The posthog-php and posthog-ruby ❌ entries above were
last re-checked at `0cb46803` and `bba243b2` and carry forward unchanged; posthog-go's and
posthog-dotnet's were re-checked this run at `e2b22ed2` and `11b3f838`.
| posthog-dotnet | Get Feature Flag Payload | Backward-compatible | **Half closed 2026-12-07** — the malformed-payload defect is fixed by `FeatureFlag.ParsePayloadOrNull`, which also closed the Get Feature Flags And Payloads row. Still ❌ on the missing API alone: no standalone `GetFeatureFlagPayloadAsync(key, distinctId)` and no `matchValue` override — [posthog-dotnet.md#n15](posthog-dotnet.md) |
| posthog-dotnet | Logs | Backward-compatible | Entirely unimplemented — [posthog-dotnet.md#n22](posthog-dotnet.md) |
| posthog-dotnet | Set/Reset Person/Group Properties For Flags (×4) | Backward-compatible | Zero implementation despite `@both`-tagged, server-satisfiable acceptance scenarios — [posthog-dotnet.md#n23](posthog-dotnet.md) |
| posthog-dotnet | Retry Queue | Needs deprecation path | `AsyncBatchHandler` dequeues before send and never requeues on failure; any transient 5xx permanently drops the batch — [posthog-dotnet.md#n24](posthog-dotnet.md) |
| posthog-dotnet | Traces | Backward-compatible | Entirely unimplemented — [posthog-dotnet.md#n26](posthog-dotnet.md) |

### 🟡 Partial (highlights — see per-SDK files for the full list)

| SDK | Contract | Backwards-compat verdict | Note |
|---|---|---|---|
| posthog-react-native | Session Replay Network Timing | Backward-compatible | **New row 2026-12-28.** Shipped on both platforms at 5.6.2 + plugin 3.2.0, with five divergences the spec names: iOS folds the remote gate into the local option once at native setup, Android binds its capture delegate at request start, `reset()` records an in-flight request in the old session, and `shutdown()` does not stop native (PostHog/posthog-js#6350) — [posthog-react-native.md#n39](posthog-react-native.md) |
| posthog-react-native | Setup | Backward-compatible | **New 2026-12-28, on changed applicability (was ✅).** No `superProperties` option on `PostHogOptions` or `PostHogProvider`, so launch-time metadata cannot reach `Application Opened` or the first `$screen` — [posthog-react-native.md#n27](posthog-react-native.md) |
| posthog-react-native | Session Replay Privacy | Backward-compatible | **Gap grew 2026-12-28.** [#338](https://github.com/PostHog/sdk-specs/pull/338) added "React Native captures network headers and bodies in JavaScript"; none of `captureNetworkHeaders`, `captureNetworkBodies` or `maskCapturedNetworkRequest` exists, so all four of its scenarios fail. posthog-kmp 1.5.0 has shipped the same surface — [posthog-react-native.md#n26](posthog-react-native.md) |
| posthog-kmp | Session Replay Trigger Groups | Backward-compatible | **New row 2026-12-28.** Entirely inherited, which the spec's hybrid carve-out sanctions; 🟡 because both mobile delegates report `$feature_flag_called` on the flag leg, which [#312](https://github.com/PostHog/sdk-specs/pull/312) forbids — [posthog-kmp.md#n40](posthog-kmp.md) |
| posthog-kmp | Session Replay Network Timing | Backward-compatible | **New row 2026-12-28.** Android capture shipped in 1.5.0 (`PostHogOkHttpInterceptor` bound through `PostHogNetworkBinding`), contradicting the spec's own applicability text; 🟡 only on divergences inherited from posthog-ios and posthog-android — [posthog-kmp.md#n39](posthog-kmp.md) |
| posthog-kmp | Setup | Backward-compatible | **Half-closed and re-opened 2026-12-28.** The Android repeated-setup leak is fixed (`previous?.close()`), the JVM one is not, and [#245](https://github.com/PostHog/sdk-specs/pull/245) adds a `superProperties` gap the spec names KMP in twice — [posthog-kmp.md#n24](posthog-kmp.md) |
| posthog-ruby | Flag Definition Loader | Backward-compatible | **New 2026-12-28 (was ✅).** [#305](https://github.com/PostHog/sdk-specs/pull/305) requires retaining the feed's `timezone` with the snapshot and round-tripping it through the cache provider; `grep -rni timezone lib/` returns nothing. Blocks the date rules in [n15](posthog-ruby.md) and the Flag Rules V2 work in [n25](posthog-ruby.md) — [posthog-ruby.md#n24](posthog-ruby.md) |
| posthog-ruby | Setup | Backward-compatible | **New 2026-12-28, on changed applicability (was ✅).** No `super_properties` on the constructor; the only way to put a property on every event is per-request `Internal::Context` or a `before_send` hook — [posthog-ruby.md#n19](posthog-ruby.md) |
| posthog-ruby | Feature Flag Called Tracker | Backward-compatible | **Gap grew 2026-12-28.** Still missing all ten session-attribution properties, and now also all seven ingestion inputs [#281](https://github.com/PostHog/sdk-specs/pull/281) added — on a server SDK that means a minimized flag call loses a caller-supplied `$ip` and is geolocated to the app server — [posthog-ruby.md#n7](posthog-ruby.md) |
| posthog-ruby | MCP Analytics | Backward-compatible | **Re-scored 2026-12-28.** `$mcp_input_required` and declared client capabilities now ship; `$mcp_interface` is still never emitted (the only `required`-tier gap), and [#335](https://github.com/PostHog/sdk-specs/pull/335)'s `$mcp_task_created` / `$mcp_is_task` are absent — [posthog-ruby.md#n21](posthog-ruby.md) |
| posthog-node | Setup | Backward-compatible | **New 2026-12-21, on changed applicability.** [#245](https://github.com/PostHog/sdk-specs/pull/245) made `setup` `both`; node accepts no `superProperties` (or `superOptions`) at construction, though the `register()` store the spec says to seed exists and works — [posthog-node.md#n30](posthog-node.md) |
| posthog-node | Flush | Backward-compatible | **Rewritten 2026-12-21, and no longer latent.** Capture v1 is now the only path. The lane requeues a network failure (`keepUnsent`), but passes no `onDeferred`, so a batch whose final attempt gets a retryable HTTP status (429/5xx) is reported and dropped instead of kept — [posthog-node.md#n9](posthog-node.md) |
| posthog-java | Setup | Backward-compatible | **New 2026-12-21, on changed applicability (was ✅).** No `superProperties` on `PostHogConfig`, and no runtime `register()` either, so there is no way to put a property on every event at initialization — [posthog-java.md#n23](posthog-java.md) |
| posthog-java | Flag Definition Loader | Backward-compatible | **New 2026-12-21, on new spec text (was ✅).** The loader reads no top-level `timezone` from the definitions feed and the cache provider does not round-trip one, so the evaluator cannot read dates the way the flags service does — [posthog-java.md#n9](posthog-java.md) |
| posthog-java | Flag Rules V2 Local Evaluation | Backward-compatible | **New row 2026-12-21.** Unimplemented, and abstaining correctly: the legacy definitions route carries no `v` parameter. Net-new feature, not a defect — [posthog-java.md#n31](posthog-java.md) |
| posthog-java | Local Feature Flag Evaluator | Mixed (see note) | **Re-grounded 2026-12-21.** Holdouts and `early_exit` are now implemented. What remains is the rewritten group-aggregation rule: a missing flag-level group key still resolves the flag `false` outright, and per-condition `aggregation_group_type_index` is never read — [posthog-java.md#n18](posthog-java.md) |
| posthog-flutter | Session Replay Trigger Groups | Backward-compatible (not Flutter's to make) | **New row 2026-12-21.** No Dart surface by design; inherits the pinned native SDKs, both of which still report `$feature_flag_called` on the flag leg — [posthog-flutter.md#n42](posthog-flutter.md) |
| posthog-flutter | Setup | Backward-compatible | **Widened 2026-12-21.** #245's wrapper clause names Flutter: `config.superProperties` must reach the native setup configuration before native setup runs. There is no such setting — [posthog-flutter.md#n31](posthog-flutter.md) |
| posthog-android | Session Replay Ingestion Controls | Backward-compatible | The V1 linked-flag read still sends `$feature_flag_called`, which #312 reversed on 2026-12-12; [posthog-android#1061](https://github.com/PostHog/posthog-android/pull/1061) open — [posthog-android.md#n18](posthog-android.md) |
| posthog-android | Session Replay Trigger Groups | Backward-compatible | Same reversal, on the flag leg — [posthog-android.md#n41](posthog-android.md) |
| posthog-android | Surveys | Backward-compatible | Eligibility flag reads are silent only for the `survey-targeting-` prefix; #312 requires silence for every key — [posthog-android.md#n22](posthog-android.md) |
| posthog-ios | Session Replay Ingestion Controls | Backward-compatible | Same V1 linked-flag report as android; [posthog-ios#1203](https://github.com/PostHog/posthog-ios/pull/1203) open — [posthog-ios.md#n32](posthog-ios.md) |
| posthog-ios | Session Replay Trigger Groups | Backward-compatible | Same reversal, on the flag leg; suppressed only when the client-level flag-event switch is off, which the spec says is not enough — [posthog-ios.md#n31](posthog-ios.md) |
| posthog-ios | Surveys | Backward-compatible | Same prefix-only eligibility suppression as android — [posthog-ios.md#n29](posthog-ios.md) |
| posthog-python | Flag Rules V2 Local Evaluation | **Unknown — human decision** | Implemented, but reads offset-less dates in the project's timezone where the merged spec says UTC; the SDK is arguably ahead of the contract and [#305](https://github.com/PostHog/sdk-specs/pull/305) is open — [posthog-python.md#n27](posthog-python.md) |
| posthog-go | Get Remote Config Payload | **Needs deprecation path** (one item) | **New 2026-12-07.** The weakest implementation of this capability: `GetRemoteConfigPayload` returns `(string, error)` and unmarshals the body into a `string`, so there is no second JSON parse — the caller gets the payload's *text* — and a body that is the payload itself fails outright. Fixing it means a new method and a deprecation, because the return type has to change. The request half is strong: dot segments refused, `RawPath` set so an escaped key stays one segment, one request with no retry. Blank credentials also slip through — [posthog-go.md#n23](posthog-go.md) |
| posthog-dotnet | Get Remote Config Payload | Backward-compatible | **New 2026-12-07, and the best implementation scored so far.** Dot segments refused, key percent-encoded, the second JSON parse correct and conditional, a non-string body accepted, one request with no retry or caching, disabled checked before the secret key. The only gaps: a blank or whitespace-only project token and secret key are not treated as missing, and an empty 2xx body (PostHog's answer for a flag with no payload) is logged as an error — [posthog-dotnet.md#n27](posthog-dotnet.md) |
| posthog-dotnet · posthog-go | Flag Rules V2 Local Evaluation | Backward-compatible | **New 2026-12-07, and new capability.** Neither implements it; **both abstain correctly** by sending no `v` parameter on the definitions request, which is what the spec asks of an SDK without the evaluator. Scored 🟡 because the capability is unimplemented, not because anything contradicts the spec. Treat as net-new feature work sequenced behind `/flags?v=4` and `$experiment_exposure` — [dotnet#n28](posthog-dotnet.md) · [go#n24](posthog-go.md) |
| posthog-dotnet · posthog-go | Local Feature Flag Evaluator | Backward-compatible | **New detail 2026-12-07, and it replaces a much longer list.** Both closed the holdout gap and implemented essentially every flag-evaluator requirement of the last two cycles, including [#246](https://github.com/PostHog/sdk-specs/pull/246)'s dependency-own-context rule that python, php and ruby all fail, and (on .NET) the known-absent input the previous run found nowhere. Both are held at 🟡 by one rule five days old: [#285](https://github.com/PostHog/sdk-specs/pull/285) makes an untyped property filter unsupported, and both deliberately read it as a `person` filter — [dotnet#n21](posthog-dotnet.md) · [go#n15](posthog-go.md) |
| posthog-dotnet · posthog-go | Feature Flag Called Tracker | Backward-compatible | **New detail 2026-12-07.** [#281](https://github.com/PostHog/sdk-specs/pull/281) added six ingestion inputs to the minimal-event allowlist. **posthog-go has all six** and is the first SDK in the matrix to, ahead of posthog-python's reference list; posthog-dotnet has none. Both are still missing the 10 session-attribution properties from the earlier fix, and both correctly strip `$current_url` and the session-initial device properties — [dotnet#n10](posthog-dotnet.md) · [go#n7](posthog-go.md) |
| posthog-js | MCP Analytics | Backward-compatible | **Narrowed 2026-12-07.** `@posthog/mcp` 1.2.2 → 1.13.0 closed three of four gaps — the client conversation id table, `$mcp_session_source`, and the `captureErrorMessages` option — plus `$mcp_input_required`, and meets [#268](https://github.com/PostHog/sdk-specs/pull/268)'s host properties by name. The one gap left: no error classifier and no `$mcp_error_expected`, so an expected failure counts as a server error — [posthog-js.md#n37](posthog-js.md) |
| posthog-go · posthog-ruby | MCP Analytics | Backward-compatible | **New shared detail 2026-12-07.** Both now carry the full six-row client conversation id table, and **neither ever emits `$mcp_interface`**, which the spec marks `required` on every MCP event. `@posthog/mcp` does emit it. One gap, two SDKs, same shape — [go#n17](posthog-go.md) · [ruby#n20](posthog-ruby.md) |
| posthog-dotnet | Capture AI | Backward-compatible | **Widened 2026-12-07.** .NET ships AI support (`src/PostHog.AI/`) but not `capture_ai`, which the spec sanctions for an SDK that has not adopted the contract — so the row stays 🟡. But the contract grew this cycle by an **AI lane** requirement and [#276](https://github.com/PostHog/sdk-specs/pull/276)/[#295](https://github.com/PostHog/sdk-specs/pull/295)'s oversized-event rule, neither of which exists, so the distance to adoption is materially wider — [posthog-dotnet.md#n4](posthog-dotnet.md) |
| posthog-ruby | Get Remote Config Payload | Backward-compatible | **New 2026-11-30.** The weakest implementation of this capability so far: no secret-key check at all, raw key interpolation (a key with a space raises `URI::InvalidURIError`), `:status` merged into the returned payload, no second JSON decode, and the normal empty-body answer returns a fabricated error hash instead of no result — [posthog-ruby.md#n23](posthog-ruby.md) |
| posthog-python | Get Remote Config Payload | **Needs deprecation path** (one item) | **New 2026-11-30.** Key interpolated unencoded, blank credentials not treated as missing, and the second JSON parse is missing — so the caller gets the payload's JSON *text*. Fixing the last one is observable to a caller already compensating with their own `json.loads()` — [posthog-python.md#n26](posthog-python.md) |
| posthog-python | Experiment Exposure | Backward-compatible | **New 2026-11-30.** The remote path is the matrix's most complete implementation; a **locally evaluated** split sends no `$experiment_exposure` at all. Same shape as posthog-node — [posthog-python.md#n25](posthog-python.md) |
| posthog-php | Get Remote Config Payload | Backward-compatible | **New 2026-11-30.** Best implementation of this capability so far; the only gap is that a blank or whitespace-only project token or secret key is not treated as missing — [posthog-php.md#n20](posthog-php.md) |
| posthog-python · php · ruby | Local Feature Flag Evaluator | Backward-compatible | **New detail 2026-11-30.** All three evaluate a flag **dependency** in the caller's context rather than the referenced flag's own, against [#246](https://github.com/PostHog/sdk-specs/pull/246) — a cross-aggregation dependency resolves locally to a value `/flags` disagrees with. None of the three has the known-absent input from [#233](https://github.com/PostHog/sdk-specs/pull/233)/[#239](https://github.com/PostHog/sdk-specs/pull/239). All three **do** implement [#245](https://github.com/PostHog/sdk-specs/pull/245) — [python#n19](posthog-python.md) · [php#n12](posthog-php.md) · [ruby#n15](posthog-ruby.md) |
| posthog-python | MCP Analytics | Backward-compatible | **New detail 2026-11-30.** `$mcp_session_source` is never emitted, and none of the six client conversation id rows is read, so a ChatGPT, Claude or Cursor conversation is grouped by handle or transport. `$mcp_unknown_tool` and `flush()` landed since the last audit — [posthog-python.md#n20](posthog-python.md) |
| posthog-ruby | MCP Analytics | Backward-compatible | **Narrowed 2026-11-30, from three gaps to one.** Client conversation ids (all six rows) and `$mcp_session_source` shipped in 3.36.0 and `flush()` in 3.35.3; the only remaining `required`-tier gap is `$mcp_interface`, never emitted — [posthog-ruby.md#n21](posthog-ruby.md) |
| posthog-java | Feature Flag Called Tracker | Backward-compatible | **New 2026-11-23.** A missing flag reports `$feature_flag_response: ""`, the one rendering [#202](https://github.com/PostHog/sdk-specs/pull/202) forbids; in the shared core, so it hits posthog-android too — [posthog-java.md#n8](posthog-java.md) |
| posthog-node | Experiment Exposure | Backward-compatible | **New 2026-11-23.** A locally evaluated experiment split sends no `$experiment_exposure`; local evaluation carries no config version 2 attribution — [posthog-node.md#n28](posthog-node.md) |
| posthog-node | Get Remote Config Payload | Needs deprecation path | **New 2026-11-23.** Flag key interpolated unencoded (a key with `/`, `?`, `#` or `..` leaves the route); blank credentials not treated as missing; a missing secret key throws instead of warning — [posthog-node.md#n29](posthog-node.md) |
| posthog-java | Get Remote Config Payload | Backward-compatible | **New 2026-11-23.** Only gap: a whitespace-only project token or secret key is not treated as missing — [posthog-java.md#n30](posthog-java.md) |
| posthog-java | Evaluate Flags | Backward-compatible | **New 2026-11-23.** Probe-wait timeout applies per probe, not one deadline per evaluation ([#231](https://github.com/PostHog/sdk-specs/pull/231)) — [posthog-java.md#n27](posthog-java.md) |
| posthog-node | Feature Flag Called Tracker | Backward-compatible | **New 2026-11-23.** A locally evaluated read omits `$feature_flag_version` ([#168](https://github.com/PostHog/sdk-specs/pull/168)) — [posthog-node.md#n21](posthog-node.md) |
| posthog-node | Flag Definition Loader | Backward-compatible | **New 2026-11-23.** `reloadFeatureFlags()` resolves after a failed refresh ([#229](https://github.com/PostHog/sdk-specs/pull/229)) — [posthog-node.md#n22](posthog-node.md) |
| posthog-node | Capture Exception | Backward-compatible | **New 2026-11-23.** A synthesized stack keeps the SDK's own capture frame ([#224](https://github.com/PostHog/sdk-specs/pull/224)) — [posthog-node.md#n7](posthog-node.md) |
| posthog-react-native | Set Person Properties | Backward-compatible | **New 2026-11-23.** The dedup hash is kept for an update that may not process the person ([#208](https://github.com/PostHog/sdk-specs/pull/208)) — [posthog-react-native.md#n35](posthog-react-native.md) |
| posthog-react-native | Capture Exception | Backward-compatible | **New 2026-11-23.** Synthesized stacks keep `captureException` and `captureExceptionInternal` frames ([#224](https://github.com/PostHog/sdk-specs/pull/224)) — [posthog-react-native.md#n33](posthog-react-native.md) |
| posthog-react-native | Capture | Backward-compatible | **New 2026-11-23.** `$active_feature_flags` lists an empty-variant flag, and a registered `$process_person_profile` reaches identity events — [posthog-react-native.md#n5](posthog-react-native.md) |
| posthog-react-native | Get Feature Flag Result | Backward-compatible | **New 2026-11-23.** An empty variant `""` reads `enabled: true`; shared `@posthog/core` gap — [posthog-react-native.md#n11](posthog-react-native.md) |
| posthog-dotnet | Get Feature Flag Result | Backward-compatible | **New 2026-11-16.** An empty variant `""` reads `enabled: true`; the spec requires `enabled: false, variant: ""` — [posthog-dotnet.md#n16](posthog-dotnet.md) |
| posthog-dotnet | Local Feature Flag Evaluator | Backward-compatible | **New 2026-11-16.** No `filters.feature_enrollment` support, so enrollment-gated flags run straight through targeting — [posthog-dotnet.md#n21](posthog-dotnet.md) |
| posthog-js | Capture | Backward-compatible | **New 2026-11-16.** `Set` property values serialize as `{}` — [posthog-js.md#n2](posthog-js.md) |
| posthog-js | MCP Analytics | Backward-compatible | **New 2026-11-16.** No client conversation ids from `_meta`, no `$mcp_session_source`, no error classifier / `$mcp_error_expected`, no error message capture option (the previous unknown-tool gap is fixed) — [posthog-js.md#n37](posthog-js.md) |
| posthog-js | Consent Gating | Backward-compatible | Opt-out drop has no logged reason; persistence writes are only opt-out-gated when explicitly configured — [posthog-js.md#n21](posthog-js.md) |
| posthog-js | Retry Queue | Needs deprecation path | Unbounded queue, 429 not retried, no `Retry-After` — [posthog-js.md#n28](posthog-js.md) |
| posthog-js | Session Manager | Needs deprecation path | Idle-rotation is skipped whenever the session id is read via the read-only `get_session_id()` path — [posthog-js.md#n29](posthog-js.md) |
| posthog-js | Surveys | Needs deprecation path | Opt-out doesn't block survey display/fetch outside cookieless mode — [posthog-js.md#n32](posthog-js.md) |
| posthog-js | Logs | Needs deprecation path | Queue is in-memory-only and wiped on `reset()`; OTLP attribute-encoding and 408/`Retry-After` gaps — [posthog-js.md#n33](posthog-js.md) |
| posthog-python | Flush | Breaking | Failed batches are dropped, not retained — requeue-for-retry would change delivery/ordering semantics — [posthog-python.md#n6](posthog-python.md) |
| posthog-python | Retry Queue | Needs deprecation path | Same drop-on-failure behavior with observable `on_error`/blocking-timing implications — [posthog-python.md#n17](posthog-python.md) |
| posthog-python | Is Feature Enabled | Backward-compatible | Legacy `feature_enabled()` still lacks a caller default, but its designated successor `evaluate_flags(...).is_enabled(default_value=...)` fully satisfies the spec — upgraded from ❌ last run — [posthog-python.md#n9](posthog-python.md) |
| posthog-python | Capture | Backward-compatible | **New this run** — `$release_id` is stamped correctly on the shared path but is absent from the minimized `$feature_flag_called` allowlist, which the capture spec now says SHALL retain it — [posthog-python.md#n4](posthog-python.md) |
| posthog-python | Exception Event Metadata | Needs deprecation path | **Upgraded from ❌** — linkage, nested-`handled` omission, the 50-entry cap, real `handled: False` from the uncaught hooks and `$exception_level` all landed; only the caller-property-bag override remains, and it already ships a `DeprecationWarning` naming the next major — [posthog-python.md#n14](posthog-python.md) |
| posthog-python | Retry Queue | Backward-compatible | **New this run** — correct exponential backoff with `Retry-After` as a floor, but no jitter anywhere, so a refused fleet returns in lockstep (#132) — [posthog-python.md#n16](posthog-python.md) |
| posthog-python | MCP Analytics | Backward-compatible | **New this run** — object keys are copied verbatim instead of getting the same redaction passes as string values, which [#150](https://github.com/PostHog/sdk-specs/pull/150) records as an SDK-side change; plus the two pre-existing optional-event gaps — [posthog-python.md#n20](posthog-python.md) |
| posthog-node | Retry Queue | Backward-compatible | **New this run** — the package ships a correct jitter helper but uses it only for logs and traces; the analytics-events queue still waits a fixed 3,000 ms with no backoff and no `Retry-After` (shared `@posthog/core`, so react-native and browser inherit it) — [posthog-node.md#n25](posthog-node.md) |
| posthog-java | Evaluate Flags | Backward-compatible | **New row** — the matrix's only working negative-knowledge implementation, but its snapshot accessors take no per-read `sendFeatureFlagEvents` (#111) and `isEnabled` takes no caller default — [posthog-java.md#n27](posthog-java.md) |
| posthog-java | Retry Queue | Backward-compatible | **New this run** — linear 5 s→60 s backoff with no jitter and no visible `Retry-After` handling (#132) — [posthog-java.md#n21](posthog-java.md) |
| posthog-python | HTTP Client | Backward-compatible | **Downgraded from ✅ on new spec text** — a blanket `except requests.exceptions.ConnectionError` retries a *refused* flags connection, which the spec now says SHALL NOT be retried — [posthog-python.md#n18](posthog-python.md) |
| posthog-python | Local Feature Flag Evaluator | Backward-compatible | **Downgraded from ✅ on new spec text** — holdouts *are* implemented (first SDK in this matrix), but a boolean group key buckets on Python's `"True"` spelling instead of going inconclusive — [posthog-python.md#n19](posthog-python.md) |
| posthog-python | Evaluate Flags | Backward-compatible | No negative-knowledge retention (a deleted key re-probes `/flags` forever), and **new this run** its snapshot accessors take no per-read `sendFeatureFlagEvents`, which #111 now requires — [posthog-python.md#n17](posthog-python.md) |
| posthog-python | MCP Analytics | Backward-compatible | **New this run** — `posthog/mcp` is a strong first implementation with the exact 102,400-byte bound, but neither `$mcp_unknown_tool` nor `$mcp_input_required` ships, and the `$exception` side-car omits `$exception_source: "mcp.tool_call"` and never sets `synthetic` — [posthog-python.md#n20](posthog-python.md) |
| posthog-node | Capture | Backward-compatible | **New this run** — `$release_id` is resolved and trimmed correctly but applied only on the exception paths, so ordinary captures, `alias`, `groupIdentify` and `identify` carry none — [posthog-node.md#n5](posthog-node.md) |
| posthog-node | Exception Event Metadata / Capture Exception | Mixed (see notes) | **Both upgraded from ❌** — `@posthog/core` now emits `exception_id`/`parent_id` linkage with no inherited `handled`, and the uncaught listeners pass real metadata; three gaps remain (no `$exception_source`, hardcoded `$exception_level: 'error'`, caller bag overrides reserved keys), all in shared code that posthog-js and posthog-react-native inherit — [posthog-node.md#n20](posthog-node.md) |
| posthog-node | Is Feature Enabled | Backward-compatible | **Upgraded from ❌** — `FeatureFlagEvaluations.isEnabled(key, { defaultValue })` now satisfies the hard caller-default `SHALL`; only the legacy getter lacks it — [posthog-node.md#n13](posthog-node.md) |
| posthog-node | Evaluate Flags | Backward-compatible | No negative-knowledge retention. #111's per-read `sendFeatureFlagEvents` **is** satisfied, unlike python and java — [posthog-node.md#n10](posthog-node.md) |
| posthog-node | MCP Analytics | Backward-compatible | **New this run** — `@posthog/mcp` emits neither optional event and misreports an unknown tool as a failed `$mcp_tool_call`; see the ownership question above about whether this row belongs to node or js — [posthog-node.md#n26](posthog-node.md) |
| posthog-node | Feature Flag Called Tracker | Backward-compatible | Allowlist itself is fully compliant (inherited from posthog-js via shared `@posthog/core`), but capacity eviction is a full clear rather than incremental, violating the spec's anti-thundering-herd requirement — [posthog-node.md#n19](posthog-node.md) |
| posthog-php | Feature Flag Called Tracker | Backward-compatible | Minimal-event allowlist missing the same 10 session-attribution properties as python/android — [posthog-php.md#n6](posthog-php.md) |
| posthog-php | HTTP Client | Backward-compatible | `/flags` retry backoff starts at 100ms instead of the spec-mandated 300ms/600ms schedule — [posthog-php.md#n10](posthog-php.md) |
| posthog-php | Local Feature Flag Evaluator | Backward-compatible | Experiment holdouts entirely unimplemented — a flag with a holdout evaluates locally as if it had none, silently disagreeing with the backend — [posthog-php.md#n12](posthog-php.md) |
| posthog-php | Evaluate Flags | Backward-compatible | No negative-knowledge retention or probe coordination, so a requested-but-deleted key re-probes `/flags` on every call forever — [posthog-php.md#n3](posthog-php.md) |
| posthog-php | Get Feature Flag Payload | Backward-compatible | Malformed payloads correctly return `null` but are never logged, which the new requirement mandates — [posthog-php.md#n8](posthog-php.md) |
| posthog-php | Capture | Backward-compatible | Null-valued object properties are serialized as JSON `null` rather than dropped (new requirement); no opt-out mechanism exists at all — [posthog-php.md#n1](posthog-php.md) |
| posthog-ruby | Local Feature Flag Evaluator | Backward-compatible | Same holdout gap as php; the rest of the expanded matching spec (versioned matching, Unicode-vs-ASCII lowercase split, presence semantics) is correct — [posthog-ruby.md#n15](posthog-ruby.md) |
| posthog-ruby | Evaluate Flags | Backward-compatible | Same missing negative-knowledge retention as php, plus raw-string payloads inherited from `parse_payload` — [posthog-ruby.md#n5](posthog-ruby.md) |
| posthog-ruby | Get Feature Flag Result | Needs deprecation path | Result fields are correctly preserved, but the payload field carries the raw malformed string — [posthog-ruby.md#n11](posthog-ruby.md) |
| posthog-ruby | Capture | Backward-compatible | Null-valued object properties serialized as JSON `null`; sub-second precision truncated to 3 digits (UTC normalization itself is correct) — [posthog-ruby.md#n3](posthog-ruby.md) |
| posthog-ruby | Alias / Capture / Group Identify | Breaking | Raises `ArgumentError` on missing required fields (asserted by the SDK's own test suite) instead of the spec's silent-drop-with-warning — [posthog-ruby.md#n1](posthog-ruby.md) |
| posthog-ruby | Feature Flag Called Tracker | Backward-compatible | Same allowlist gap as python/android/php, plus a full-`clear` on capacity instead of incremental LRU eviction — [posthog-ruby.md#n7](posthog-ruby.md) |
| posthog-ruby | Retry Queue | Needs deprecation path | Failed batches dropped rather than requeued, with observable `on_error`/timing implications — [posthog-ruby.md#n18](posthog-ruby.md) |
| posthog-go | Flush / Retry Queue | Breaking (core issue) | Once a batch's local retry budget is exhausted, both wire pipelines permanently drop it rather than requeuing — [posthog-go.md#n9](posthog-go.md) |
| posthog-go | Feature Flag Called Tracker | Backward-compatible | Allowlist missing the same 10 session-attribution properties as python/android/ios/php/ruby; `Close()` also never purges the dedup LRU — [posthog-go.md#n7](posthog-go.md) |
| posthog-go | Flag Definition Loader | Backward-compatible | The cache-provider gap is closed (`FlagDefinitionCacheProvider`, `flag_definition_cache.go:15-31`, fail-safe in both directions); still 🟡 because a 401/403 from the definitions endpoint falls into the generic non-200 branch, with only 402 handled explicitly (`featureflags.go:777`) — [posthog-go.md#n8](posthog-go.md) |
| posthog-java | Before Send Hook | Backward-compatible | Chaining bug — passes the *original* event to every hook instead of the running mutated event, so a second hook never sees the first hook's changes — [posthog-java.md#n2](posthog-java.md) |
| posthog-java | Shutdown | Backward-compatible | `close()` never calls `queue.flush()`, only cancels the timer — sub-threshold events are silently lost — [posthog-java.md#n24](posthog-java.md) |
| posthog-java | Feature Flag Called Tracker | Backward-compatible | Same 10-property allowlist gap as posthog-ruby/-node/-php — [posthog-java.md#n8](posthog-java.md) |
| posthog-java | Local Feature Flag Evaluator | Mixed (see note) | Missing group context resolves to a hard `false` instead of falling back to remote evaluation (**Needs deprecation path**); **and**, newly confirmed this run, the `starts_with`/`not_starts_with`/`ends_with`/`not_ends_with` operator family added to the spec in `2036abd` is entirely unimplemented — every flag using them degrades safely to remote evaluation rather than returning a wrong answer (**Backward-compatible** to add) — [posthog-java.md#n18](posthog-java.md) |
| posthog-dotnet | Feature Flag Called Tracker | Backward-compatible | Same 10-property allowlist gap as every other server SDK audited; otherwise a well-built tracker (incremental eviction, group normalization) — [posthog-dotnet.md#n10](posthog-dotnet.md) |
| posthog-dotnet | Setup | Needs deprecation path | Re-`Init` silently swaps the default client's config today; adding a double-init guard changes behavior some callers may rely on — [posthog-dotnet.md#n25](posthog-dotnet.md) |
| posthog-dotnet | Identify | Breaking or Backward-compatible (implementation-dependent) | Missing/empty `distinctId` silently succeeds today; spec text calls for either a raise (breaking) or drop-with-log (backward-compatible) — [posthog-dotnet.md#n19](posthog-dotnet.md) |
| posthog-go | MCP Analytics | Backward-compatible | **New this run** — strong first implementation, but the `$exception` side-car omits `$exception_source: "mcp.tool_call"` and hardcodes `mechanism.synthetic: true` on a path only reached for a thrown error, inverting the spec's rule; no `client_metadata` intent source (the manual API rejects the value) — [posthog-go.md#n17](posthog-go.md) |
| posthog-go | Evaluate Flags | Backward-compatible | **New this run** — no negative-knowledge retention (a deleted key re-probes `/flags` forever) and no JSON validation on `GetFlagPayload` — [posthog-go.md#n5](posthog-go.md) |
| posthog-php | Retry Queue | Backward-compatible | **New this run, downgraded from ✅** — ingestion retries are a plain 100/200/400 ms doubling schedule with no jitter, while the SDK's own new `Emails` client jitters on `[0.8, 1.2]` — [posthog-php.md#n18](posthog-php.md) |
| posthog-ruby | MCP Analytics | Backward-compatible | **New this run** — a 3,798-line `lib/posthog/mcp/` package the spec's applicability table still records as "not yet"; the required `$mcp_interface` is never emitted, and the client-conversation-id rung added by #175/#176 is absent — [posthog-ruby.md#n21](posthog-ruby.md) |
| posthog-go | Retry Queue | Backward-compatible | **Added this run** — a third gap on an existing 🟡: `NewBackoff` supports jitter and every ingestion and flag call site passes `jitter: 0` (`backoff.go:36`, `flags.go:220`); only `Emails` jitters — [posthog-go.md#n19](posthog-go.md) |
| posthog-go | MCP Analytics | Backward-compatible | **Added this run** — the required `$mcp_interface` is never emitted and the client-conversation-id rung from #175/#176 is absent, on top of the three `$exception` side-car gaps already recorded — [posthog-go.md#n17](posthog-go.md) |
| posthog-go | Local Feature Flag Evaluator | Backward-compatible | **Downgraded from ✅ this run on new spec text** — experiment holdouts entirely unimplemented (`grep holdout`: zero matches); every other new matching requirement is met — [posthog-go.md#n15](posthog-go.md) |
| posthog-dotnet | Evaluate Flags | Backward-compatible | **New this run** — good control flow, but no negative-knowledge retention, and an unguarded `JsonDocument.Parse` makes a malformed payload throw during flag construction, discarding the whole remote response — [posthog-dotnet.md#n7](posthog-dotnet.md) |
| posthog-dotnet | Capture AI | Backward-compatible | **New this run** — `PostHog.AI` ships real `$ai_*` support but routes it through ordinary `Capture(...)` to `batch`; no `CaptureAi` surface and no isolated AI route with the larger payload allowance — [posthog-dotnet.md#n4](posthog-dotnet.md) |
| posthog-dotnet | Local Feature Flag Evaluator | Backward-compatible | **Downgraded from ✅ this run on new spec text** — experiment holdouts entirely unimplemented; every other new matching requirement is met — [posthog-dotnet.md#n21](posthog-dotnet.md) |
| posthog-dotnet | Get Feature Flags And Payloads | Backward-compatible | **Downgraded from ✅ this run on new spec text** — one malformed payload throws out of bulk-result construction and discards every healthy flag value and sibling payload with it — [posthog-dotnet.md#n17](posthog-dotnet.md) |
| posthog-js | MCP Analytics | Backward-compatible | **New this run** — the richest implementation in the matrix, but an unknown tool is misreported as a failed `$mcp_tool_call` on both instrumentation paths (a rule the spec applies to every SDK), and neither `$mcp_unknown_tool` nor `$mcp_input_required` is emitted — [posthog-js.md#n37](posthog-js.md) |
| posthog-js | Exception Event Metadata | Backward-compatible | **New this run** — the most complete producer envelope audited (full `exception_id`/`parent_id` linkage, canonical sources, correct nested-`handled` omission, spec-exact caps), missing only `$exception_source` and a capture category on the two global handlers, which fall back to `generic` — [posthog-js.md#n35](posthog-js.md) |
| posthog-js | Session Replay Debug Properties | Backward-compatible | **New this run** — re-scored against `d078270` after #96; tiering, the `$`-prefix gate, and the 30 s throttle conform, but after `stopSessionRecording()` on a loaded recorder events keep `active`/`buffering` instead of `$recording_status: disabled` — [posthog-js.md#n36](posthog-js.md) |
| posthog-ios | Capture | Backward-compatible | **New 2026-11-16 (spec-delta check), ✅→🟡** — `Set`/`NSSet` property values are dropped rather than serialized as arrays ([#215](https://github.com/PostHog/sdk-specs/pull/215)) — [posthog-ios.md](posthog-ios.md) |
| posthog-ios | Exception Event Metadata | Backward-compatible | Chain linkage, 50-entry cap, `$exception_source`, empty `value` and UUID-less image filtering landed in PostHog/posthog-ios#931 (merged in 4.0); caller properties can still override `$exception_level`/`$exception_source` on purpose (no typed level parameter yet, and Android/JS behave the same) — [posthog-ios.md#n19](posthog-ios.md) |
| posthog-android | Exception Event Metadata | Needs deprecation path | Nested entries copy the outermost `handled`, suppressed entries have no `mechanism.source`, a single-entry list has no `exception_id: 0`, no `$exception_source`, and `$exception_level` is a documented caller override (re-audited at 4.0 `aaa23d39`) — [posthog-android.md#n7](posthog-android.md#n7) |
| posthog-android | Identify | Backward-compatible | While opted out, `identify` updates the person-properties dedup hash for a `$set` it dropped, so the same properties are skipped after opt-in (4.0 `aaa23d39`) — [posthog-android.md#n28](posthog-android.md#n28) |
| posthog-android | Get Feature Flags / Get Feature Flags And Payloads | Backward-compatible | `getAllFeatureFlags()` is the spec's android 4.0 form but returns `null` after a restart until the disk cache is loaded (4.0 `aaa23d39`) — [posthog-android.md#n9](posthog-android.md#n9) |
| posthog-android | Surveys | Backward-compatible | Submit and dismiss move the last-seen survey date (#102), and a survey with an unknown question type blocks later surveys until reset (4.0 `aaa23d39`) — [posthog-android.md#n22](posthog-android.md#n22) |
| posthog-ios | Session Replay Privacy | Backward-compatible | **Upgraded from ❌** — 4.0's screenshot-only replay removes the leaking wireframe path; SwiftUI's `postHogMask()` still wins over an enclosing `postHogNoMask()`, the reverse of the spec's precedence (over-masks, no leak) — [posthog-ios.md#n24](posthog-ios.md) |
| posthog-ios | Get Feature Flags / Get Feature Flags And Payloads | Backward-compatible | **Upgraded from ❌** — the specs now record iOS 4.0's `getAllFeatureFlags()` result list (payloads decoded per entry) as its surface; still not the canonical map shape — [posthog-ios.md#n9](posthog-ios.md) |
| posthog-ios | Session Replay Debug Properties | Backward-compatible | **New row** — tiers, 30 s window and crash-context snapshot conform; gaps on caller-supplied `$session_id` and backdated events (the `active`-after-timeout gap is fixed in 4.0) — [posthog-ios.md#n26](posthog-ios.md) |
| posthog-ios | Exception Steps | Backward-compatible | **Downgraded from ✅** — steps are byte-counted, buffered and persisted with `NSNull` members that the analytics queue and capture v1 wire later strip, so the representations the spec requires to be identical differ — [posthog-ios.md#n30](posthog-ios.md#n30) |
| posthog-flutter | Session Replay Privacy | Backward-compatible | Independent Dart replay pipeline still has no no-capture marker (a nested `PostHogUnmaskWidget` can reveal anything inside `PostHogMaskWidget`); the unmask primitive, shared sensitive-input detection, and fail-closed mask walk have all landed since the previous audit — [posthog-flutter.md#n29](posthog-flutter.md#n29) |
| posthog-flutter | Remote Config | Backward-compatible | **Resolved from ❓** — mobile delegates to the native SDK (✅ there), but the new Dart desktop core never fetches remote config at all, so Windows/Linux clients get no server-side replay or survey gating — [posthog-flutter.md#n26](posthog-flutter.md#n26) |
| posthog-flutter | Get Feature Flag Payload / Result | Backward-compatible | **6.0** — payloads are read through `getFeatureFlagResult`, and posthog-ios 4.0 returns no payload for malformed JSON; on web posthog-js still returns the raw string — [posthog-flutter.md#n15](posthog-flutter.md#n15) |
| posthog-flutter | Get Feature Flags / Get Feature Flags And Payloads | Backward-compatible | **Upgraded from ❌ (6.0)** — the specs now record `getAllFeatureFlags()`'s result list as the flutter 6.0 surface; still not the canonical map shape, and on web an empty variant reads as enabled and a malformed payload is the raw string — [posthog-flutter.md#n16](posthog-flutter.md#n16) |
| posthog-flutter | Session Replay Debug Properties | Backward-compatible | **6.0** — mobile events are built by posthog-ios/posthog-android 4.x and carry their bundles (posthog-ios 🟡); desktop sends `$recording_status: disabled`, but the Dart core also puts `$sdk_debug_session_start` and `$sdk_debug_current_session_duration` on every event, custom events included, and no SDK may send the duration — [posthog-flutter.md#n28](posthog-flutter.md#n28) |
| posthog-flutter | Retry Queue | Needs deprecation path (inherited) | **Resolved from ❓** — desktop and mobile keep failed batches queued, but Flutter Web uses posthog-js's `RetryQueue`, which drops a 429; clears with posthog-js n28 — [posthog-flutter.md#n38](posthog-flutter.md#n38) |
| posthog-flutter | Capture / Capture AI | Backward-compatible | **6.0, against #146** — the Windows/Linux Dart core replaces an empty or non-string caller `$session_id` with its own session id, so it is never lifted or dropped with a warning; native paths keep the caller's value — [posthog-flutter.md#n41](posthog-flutter.md#n41) |
| posthog-flutter | Identify | Backward-compatible | **Downgraded on new spec text (6.0)** — the Windows/Linux Dart core returns early from `identify()` while opted out, so the distinct id and flags don't follow until opt-in; #167 says opt-out is not a guard — [posthog-flutter.md#n40](posthog-flutter.md#n40) |
| posthog-flutter | Surveys | Backward-compatible | **6.0** — posthog-android still moves the last-seen survey date on submit and dismiss (#102); posthog-ios now writes it on show — [posthog-flutter.md#n35](posthog-flutter.md#n35) |
| posthog-react-native | Bootstrap | Backward-compatible | Flag-merge spread order is inverted — previously-persisted flags win over a fresh bootstrap value, the opposite of the spec's required precedence — [posthog-react-native.md#n4](posthog-react-native.md) |
| posthog-react-native | Flush / Retry Queue | Backward-compatible | Shared-core catch handler evicts an exhausted-retry HTTP failure as if delivered instead of preserving it — same defect class as posthog-node, and precisely what posthog-flutter's new Dart core gets right — [posthog-react-native.md#n9](posthog-react-native.md#n9) |
| posthog-react-native | Setup | Backward-compatible | **Downgraded on new spec text** — `PostHogProvider` still takes only `apiKey`; PR [#108](https://github.com/PostHog/sdk-specs/pull/108) names it explicitly and prescribes the non-breaking fix (add `projectToken`, deprecate `apiKey` in the same release) — [posthog-react-native.md#n27](posthog-react-native.md#n27) |
| posthog-react-native | Get Feature Flag Payload / Result / Flags And Payloads | Needs deprecation path | **Downgraded on new spec text** — shared `parsePayload` returns the raw malformed string instead of the no-payload sentinel, and logs nothing; one fix in `@posthog/core` clears all three rows and also posthog-js and posthog-node — [posthog-react-native.md#n10](posthog-react-native.md#n10) |

Full contract-by-contract detail (33 posthog-js, 21 posthog-python, 23 posthog-android, 20
posthog-ios, 26 posthog-node, 34 posthog-flutter, 31 posthog-react-native, 19 posthog-php, 21
posthog-ruby, 23 posthog-go, 19 posthog-java, and 29 posthog-dotnet non-Pass/non-N/A cells) is in
the respective per-SDK files.

## Cross-cutting pattern worth flagging

> **Reading note.** Paragraphs in this section are appended by the run that discovered the pattern
> and are not rewritten afterwards, so an unqualified "this run" inside a paragraph means the run
> that wrote it. Paragraphs below this note that are not explicitly dated were written on or before
> 2026-10-12. The 2026-10-19 additions are at the end of the section.


The **Feature Flag Called Tracker** minimal-event allowlist gap (missing session-attribution
properties from the most recently merged fix prior to this run, sdk-specs commit `b59e8b4`) is
confirmed in **8 of the 12 audited SDKs**: posthog-python, posthog-android, posthog-ios,
posthog-php, posthog-ruby, posthog-go, posthog-java, and posthog-dotnet. It was already fixed in
posthog-js, posthog-node, and posthog-react-native (all three share `@posthog/core`, so it's the
same fix inherited three times, not three independent fixes). **Updated 2026-10-19:**
posthog-flutter's status is no longer ❓ — its new Dart core implements the tracker directly for
desktop (a value-keyed dedup map, cleared on reset), and also the minimal envelope: it persists the
`minimalFlagCalledEvents` gate from `/flags` and applies the allowlist to non-experiment
`$feature_flag_called` events. Its row stays 🟡 only on the embedded Android tracker.
posthog-react-native persists the same gate in `PostHogCore` and reads it back, so its row is ✅. The 2026-08-10 re-audits of posthog-android and posthog-java independently
re-confirmed the gap is still present in both, unaffected by the intervening code drift. The
2026-10-05 re-audits of posthog-go and posthog-dotnet did the same: `grep -niE
'referring_domain|utm_source|gclid|fbclid'` returns zero matches in either SDK's non-test source
after 75 and 64 commits of drift respectively, so the gap has now survived two consecutive audits in
both.

**Experiment holdouts: the four-for-four streak is broken — two of six server SDKs now implement them.**
The requirement (sdk-specs PR [#76](https://github.com/PostHog/sdk-specs/pull/76), merged 2026-09-28) says
a flag configured with a holdout must evaluate the holdout before its release conditions so the local
answer matches the backend. posthog-php, posthog-ruby, posthog-go and posthog-dotnet all returned **zero**
`grep -rni holdout` matches at their audits. This run found the opposite in both SDKs checked:
posthog-python hashes `holdout-<value>` with the service's `-` separator and resolves the holdout before
the condition loop (`feature_flags.py:124-156`, `:405-408`), and posthog-node does the same in shared
`@posthog/core` code (`featureFlagLocalEvaluation.ts:546-580`), with `filters.holdout` carried through the
definition type. Both implementations call out the separator explicitly in comments, which suggests they
were written against the service's behavior rather than independently guessed. **These two are the
reference implementations to point the other four at** — the remaining gap is php, ruby, go, dotnet, and
java (unchecked), and it stays the highest-value single fix in the matrix because it is a silent
correctness divergence: a held-out identity gets a local answer that disagrees with the backend, with no
error and no fallback. The client SDKs have no local evaluator and are unaffected.

**Negative-knowledge retention for missing flag keys is unimplemented in every server SDK checked —
now six for six.** The Evaluate Flags requirement obliges an SDK with a successful
local-definition refresh lifecycle to remember that a requested key was absent from both the loaded
definitions and a clean remote fallback, in a finite-capacity in-memory store cleared on each
successful refresh, and to coordinate concurrent probes for the same key. posthog-php, posthog-ruby,
posthog-go, posthog-dotnet and — added this run — posthog-python and posthog-node all have none of this
machinery (no missing-key store, no definitions generation counter, no in-flight probe map). The
user-visible effect is identical in all six: a
requested-but-deleted key re-probes `/flags` on every single `evaluateFlags` call for that scope,
forever, and N concurrent evaluations missing the same key make N requests. Six for six, including both
SDKs the spec names as its reference server implementations, is the signal here: either the requirement
is harder to implement than its authors judged, or it is not where SDK authors would spend the effort.
Unlike the holdout gap
this is a cost-and-latency problem rather than a correctness one, and it is the harder of the two to
implement correctly (the spec's generation-and-probe rules are intricate), so it is worth deciding
deliberately whether to implement it uniformly or to narrow the requirement upstream.

**2026-11-02 — negative knowledge: six for six becomes six for seven, and the seventh is the
reference.** posthog-java implements the requirement in full, and the paragraph above should be read
with that correction. `PostHogFeatureFlags.kt` carries a capacity-bounded `knownMissingFlagKeys`
store, a `missingFlagKeysGeneration` counter invalidated on every successful definitions refresh, and
an `inFlightMissingFlagProbes` map that makes concurrent callers for one key wait on a single probe;
a probe response is matched against the generation it was issued under, so a refresh landing mid-probe
cannot install stale knowledge. That answers the question the paragraph above left open — the
requirement is implementable as written, and the gap on php, ruby, go, dotnet, python and node is a
prioritization fact rather than a spec-difficulty one. **The remediation on those six pages should now
point at `posthog-java`'s implementation** instead of describing one. See
[posthog-java.md#n27](posthog-java.md).

**2026-11-02 — holdouts: still two of seven.** posthog-java, the previously unchecked server SDK named
in the holdout paragraph above, returns zero `grep -rn holdout` matches in `posthog-server/src/main`.
The gap is therefore php, ruby, go, dotnet and java, with python and node as the references. Unchanged
in substance; the "unchecked" qualifier on java is now resolved.

**2026-11-02 — ingestion retry jitter is unmet across the whole server cohort.** sdk-specs
[#132](https://github.com/PostHog/sdk-specs/pull/132) (SHOULD-tier) asks that each ingestion retry wait
be scaled by random jitter so clients refused together do not return together, with `Retry-After`
remaining a floor applied after jitter. All three SDKs audited this run fail it, and the shapes differ
enough to be worth recording: **posthog-python** has a correct exponential progression and
`Retry-After` floor with no randomness; **posthog-java** uses a linear 5 s→60 s progression with no
randomness and no visible `Retry-After` handling; and **posthog-node** is the odd one — it *ships* a
spec-shaped jitter helper (`packages/core/src/utils/backoff.ts`, jitter applied to the SDK's own delay
with the header as a floor) but wires it only into the logs and traces OTLP queues, leaving the
analytics-events queue on a **fixed 3,000 ms** retry with no backoff curve at all. Because that queue
is shared `@posthog/core` code, posthog-react-native and posthog-browser inherit it, which makes
posthog-node both the cheapest fix and the one with the widest blast radius. The four server SDKs not
yet checked against #132 (php, ruby, go, dotnet) should be scored for it at their next audits.

A second cross-cutting pattern: **Is Feature Enabled**'s caller-supplied default-value parameter
(a hard spec `SHALL`, no server carve-out) is missing from the *legacy* getter in posthog-python,
posthog-node, posthog-php, posthog-ruby, posthog-go, and posthog-dotnet. **Two of those six now satisfy
it through the successor API instead**: python's `evaluate_flags(...).is_enabled(default_value=...)` and,
new this run, node's `FeatureFlagEvaluations.isEnabled(key, { defaultValue })`. The other four satisfy it
nowhere. **posthog-java** (`posthog-server`'s `com.posthog.server` package), which
correctly implements a caller-supplied default on its canonical evaluation path — worth using as the
reference implementation when fixing the other 6. Reconfirmed in posthog-go and posthog-dotnet this
run: Go's `FeatureFlagPayload` struct still has no `DefaultValue` field and
`FeatureFlagEvaluations.IsEnabled(key string) bool` still hardcodes `return false` for an unknown
flag; .NET is unchanged in the same way. The python/node successor-API shape is the migration the
remaining four should follow rather than retrofitting the legacy getters.

A third pattern: **Set/Reset Person/Group Properties For Flags** (all four contracts) have zero
persistent-override-store implementation in every server-style SDK audited — posthog-python,
posthog-node, posthog-php, posthog-ruby, posthog-go, posthog-java, and posthog-dotnet (7 of 7) —
despite `@both`-tagged, mechanically server-satisfiable acceptance scenarios in all four specs.
This is the most consistent gap in the entire matrix and the specs' own `Applicability: client`
prose vs. the acceptance files' `@both` tags should be reconciled upstream regardless of which way
remediation goes.

**Shutdown never flushes before stopping queues** recurred across posthog-android, posthog-ios,
posthog-flutter, and posthog-java's `posthog-server` (`close()` cancels the flush timer but never
calls `queue.flush()`) — all Backward-compatible fixes, all the same defect shape. The run that
wrote this paragraph reconfirmed the posthog-android and posthog-java instances. **Updated
2026-10-19:** the pattern is now down to one ❌. posthog-android's Shutdown is ✅ (`PostHog.close()`
calls `flush()` first, `PostHog.kt:536-545`), and posthog-ios's is ✅ with
PostHog/posthog-ios#924. posthog-flutter moved ❌→🟡: both native SDKs now flush and the desktop
path makes a bounded send attempt, so only Flutter Web's no-op `close` remains
([posthog-flutter.md#n32](posthog-flutter.md#n32)). posthog-java's `posthog-server` is the one
instance still failing, pending its next audit.
posthog-js's Shutdown gap is a related-but-distinct failure mode (the shutdown flag never gates
subsequent captures, rather than the queue never draining) — tracked separately under its own
note, not folded into this pattern.

**Local Feature Flag Evaluator string-operator gap (prior run).** The spec change that selected
posthog-java for the 2026-08-10 run's audit (`starts_with`/`ends_with` support, sdk-specs
`2036abd`) named six SDKs as already shipping the feature (posthog-js/node core, posthog-python,
posthog-php, posthog-ruby, posthog-go, posthog-dotnet) and flagged posthog-android, posthog-ios,
posthog-java, and posthog-flutter as unchecked. That run confirmed the operators are **N/A** for
posthog-android/posthog-ios/posthog-flutter (none have a local evaluator to extend) but are
**missing** in posthog-java's `posthog-server` despite it being the one SDK in that follow-up
list with a genuine local evaluator. Degrades safely to remote evaluation, so no incorrect answers
are being returned today.

**Exception Event Metadata is the fastest-moving contract in the matrix, and the SDKs are converging on
the same two residual gaps.** When this contract was first checked (posthog-python, posthog-node,
posthog-ios) all three hardcoded `mechanism.handled` or `$exception_level`, omitted the
`exception_id`/`parent_id` linkage, or let caller properties override SDK-owned keys — three ❌ in a row.
Two months later both SDKs re-audited this run have rebuilt their envelopes and moved ❌→🟡:
posthog-python now has full linkage, a 50-entry cap with cycle detection, nested entries that correctly
omit `handled`, and real `handled: False` from the uncaught hooks; posthog-node's shared `@posthog/core`
builder does the same with `type: 'chained'` nested entries. **What is left is the same two items in
both, plus a third in node:** `$exception_source` is never set from the capture boundary even though the
boundary is known at the call site, and an application property bag can still overwrite SDK-owned
`$exception_list`/`$exception_level`/`$exception_source` — the one thing the spec states as a flat MUST
NOT. posthog-python is ahead here: it already ships a `DeprecationWarning` naming the exact reserved keys
and the release that will stop honoring them, which is the pattern the others should copy rather than
breaking callers silently. node additionally hardcodes `$exception_level: 'error'` on a boundary that
terminates the process, where the spec says `fatal`. Because node's builder is shared, one fix in
`@posthog/core` closes the matching posthog-js and posthog-react-native gaps too. See
[posthog-python.md#n14](posthog-python.md), [posthog-node.md#n20](posthog-node.md), and
[posthog-ios.md#n19](posthog-ios.md).

**A requirement was withdrawn this run, and one SDK was right all along.** sdk-specs PR
[#103](https://github.com/PostHog/sdk-specs/pull/103) made `$exception_list[0].type`/`.value` the
canonical exception type and message and declared the flat top-level `$exception_type`/`$exception_message`
properties "not required for standard capture paths", deleting their assertions from the acceptance
scenario. posthog-python's only Capture Exception finding was that it had deliberately removed those
properties in 7.3.1 and never re-added them — so that row is now ✅ with no code change, and the audit's
previous remediation advice ("re-add them") would have been wrong to follow. **Other files still carry
this withdrawn finding and should drop it at their next audit:** posthog-android's n2 ("no top-level
`$exception_type`/`$exception_message`, only nested `$exception_list`") was listed as an ❌ Fail on
exactly this basis, and any other row whose evidence rests on the flat pair needs re-reading against
the current spec text. **Updated 2026-10-19:** posthog-android's Capture Exception row is now ✅ on
this withdrawal. It is a useful reminder that a matrix cell can go stale
because the contract moved, not because the SDK did.

**New this run — Local Feature Flag Evaluator's unrecognized-operator requirement is
correctly implemented in code but not yet test-covered.** posthog-node's evaluator correctly
returns an inconclusive/per-flag-scoped result for any operator it doesn't recognize (verified in
`packages/core`), but the acceptance `.feature` file for this capability hasn't been updated with
the new scenarios from the spec yet — a test-asset sync gap worth fixing in `sdk-specs` itself,
not an SDK defect. See [posthog-node.md#n24](posthog-node.md).

**2026-10-19 — the exception property-bag override is the matrix's most widely-shared
non-compliance.** `exception-event-metadata` line 300 is explicit: an application property bag MUST
NOT override SDK-owned `$exception_list`, `$exception_level`, `$exception_source`, or
`$debug_images`; only documented *typed* overrides participate in precedence. **Six of twelve SDKs
violate it**, and this run added three of them:

| SDK | How it violates the clause |
|---|---|
| posthog-react-native | `{ ...buildExceptionProperties(error, hint), ...finalAdditional }` — caller spread last |
| posthog-flutter | `{ '$exception_level': …, '$exception_list': …, if (properties != null) ...properties }` — caller spread last |
| posthog-android | `PostHogStateless.kt:701` **documents** it: "callers can override reserved keys such as `$exception_level`" |
| posthog-node, posthog-js | same shared `@posthog/core` path as react-native |
| posthog-ruby | caller properties override SDK-owned `$exception_list` |

All six carry a **"Needs deprecation path"** verdict for the same reason: callers may rely on the
current behaviour today, and the spec's own remedy is to ship a typed override channel (level,
source, mechanism, debug images) *first*, then stop honouring the generic key. That sequencing is a
cross-SDK decision, not six independent ones, and it is the single highest-leverage item a
maintainer could pick up from this matrix.

**2026-10-19 — the retry-queue split is now three-against-one in the right direction.** The "evict a
retryable-but-exhausted failure as if delivered" defect is confirmed in posthog-js, posthog-node,
and posthog-react-native (one shared `@posthog/core` catch handler, so one fix) and in
posthog-python/posthog-flutter's older notes. posthog-flutter's **new Dart core gets it right** —
`_doFlush` removes the batch only when the error is not transient — and posthog-android and
posthog-go already did. The correct implementation now exists in three separate codebases to copy
from, so the `@posthog/core` fix has a worked reference rather than needing a design.

**2026-10-19 — Session Replay Debug Properties is the newest contract and already splits three
ways.** Of the four client SDKs that own replay: posthog-js is the reference; **posthog-android has
all four required keys** plus a real tri-state `$recording_status`, a correct `$snapshot` exclusion
and a `disabled` fallback, deviating only on tiering/throttling;
**posthog-flutter has none of the three `$sdk_debug_replay_*` keys** and emits `$recording_status`
only on the one platform where replay does not run; and **posthog-react-native has nothing at all**
despite owning a real replay integration and already computing most of the state. Since both
flutter and react-native embed native SDKs for replay, the cheapest path for both is to surface what
android already computes across the bridge rather than reimplement it.
## Unknown (❓) cells needing human review

**None. Every cell in the matrix has a definite status, for the seventh run running.**

No Unknown was introduced on 2026-12-14. The six rows added across posthog-android, posthog-ios and
posthog-python all resolved on an explicit applicability sentence or a direct read: **Flag Rules V2
Local Evaluation** ➖ on both mobile SDKs on its `server` scope, and 🟡 on posthog-python after
reading the `v=2` request, the closed parser and the date path; **Session Replay Trigger Groups**
🟡 on both mobile SDKs after reading the shipped evaluators requirement by requirement.

**One cell this run carries a backwards-compatibility verdict of Unknown**, which is different from
an Unknown status: posthog-python's Flag Rules V2 row is a definite 🟡 against merged spec text, but
*who should change* is a maintainer's call, because the SDK's behavior matches the flags service and
the spec's own premise has gone stale. It is the first item under "Scope decisions needed".

**A known-stale ✅ a human should be aware of.** posthog-js's Session Replay Trigger Groups row was
scored ✅ on 2026-12-07, five days before [#312](https://github.com/PostHog/sdk-specs/pull/312)
forbade the flag-leg `$feature_flag_called` that the spec text cites posthog-js's
`_reportFlagCalled` as sending. The cell is very likely 🟡 today. It was **not** silently changed
this run — posthog-js was not audited, and re-scoring a row without reading the code would break
the matrix's own rule — but it should not be read as current. It is first in line for the next run.

No Unknown was introduced on 2026-12-07 either. The seven rows added across posthog-dotnet,
posthog-go and posthog-js all resolved on an explicit applicability sentence or a direct read:
**Get Remote Config Payload** 🟡 on both server SDKs against a field-by-field read of the route,
key handling, credential gate and decoding, and ➖ on posthog-js on "A client SDK SHALL NOT expose
it"; **Flag Rules V2 Local Evaluation** 🟡 on both server SDKs after confirming neither sends a `v`
parameter, and ➖ on posthog-js on its `server` scope; **Session Replay Trigger Groups** ➖ on both
server SDKs on "Server SDKs are out of scope" and ✅ on posthog-js on a read of the V2 strategy.

The closest thing to an Unknown this run is a **judgement that should be reviewed**: Flag Rules V2
Local Evaluation is scored **🟡 for an SDK that has not implemented it but abstains correctly**.
The spec makes the capability opt-in and explicitly requires a non-implementing SDK to send no `v`
parameter, so ✅ would reward doing nothing and ❌ would contradict the spec's own text. 🟡 with a
note is the conservative middle, applied identically to posthog-dotnet and posthog-go, but it is a
convention the matrix has not needed before and a maintainer may prefer a different one. If so, the
two rows move together.

No Unknown was introduced on 2026-11-30. The six rows added across posthog-python, posthog-php and
posthog-ruby all resolved on an explicit applicability sentence or a direct read of the
implementation:

- **Session Replay Trigger Groups** resolved ➖ on all three on the spec's own "Server SDKs are out
  of scope", confirmed by grep for any `sessionRecording`/`triggerGroups` reader.
- **Get Remote Config Payload** resolved 🟡 on all three against a field-by-field read of the route,
  key handling, credential gate, decoding and failure paths.
- **Experiment Exposure** resolved 🟡 on posthog-python by reading the `/flags?v=4` attribution path
  and confirming the local-evaluation branch supplies no record; php and ruby keep ➖, re-confirmed
  at `lib/Client.php:2469` and `lib/posthog/feature_flags.rb:1912`, which both still request `v=2`.

Nothing is contested on the evidence. The structural question about SDKs audited against unreleased
release branches has **resolved itself for android and ios**, which are now audited at released tags
(4.0.3 and 4.0.5); posthog-flutter is likewise at released 6.0.0. That scope item is retired.

## Scope decisions needed (human)

These are not compliance findings; they are questions about what the matrix should cover. This run
did not act on any of them unilaterally.

### New this run: whose timezone does config version 2 local evaluation read dates in?

`flag-rules-v2-local-evaluation`'s "Dates are read in UTC" says the evaluator SHALL read an
offset-less date in UTC and SHALL NOT use the host's timezone, and gives the reason: "the
definitions feed does not carry" the project's timezone. It adds that "a later change can add the
project's timezone to the feed as an optional field".

That change has effectively happened on the SDK side. posthog-python 8.17.0 reads a `timezone` field
from the definitions feed and resolves offset-less dates through it, so a local result now *matches*
what the flags service returns — which is the divergence the UTC rule explicitly accepts as a cost.
[#305](https://github.com/PostHog/sdk-specs/pull/305) is the corresponding spec change and is open.

**The decision:** merge #305 and the cell is ✅; close it and posthog-python owes a behavior change
that moves live flag evaluations for every project not on UTC. The matrix scores the cell 🟡 in the
meantime, which records the divergence without taking the decision. **Nothing should change in the
SDK before this is settled** — flipping the reading twice would move the same evaluations twice.

1. **posthog-rs should probably enter the matrix.**
   [#150](https://github.com/PostHog/sdk-specs/pull/150) added it to the `mcp-analytics` applicability
   table with a concrete surface — `posthog_rs::mcp`, feature `mcp`, rmcp adapter — and the spec's
   library-identity section names `posthog-rs-mcp` as its `$lib`. It is also cited in
   `openspec/specs/capture/spec.md` as one of two SDKs defaulting enrichment on. By the "include only
   SDKs the specs actually reference" rule that is enough. Adding it means a 14th per-SDK file and one
   more slot in the ~4-week rotation. This cycle strengthens the case:
   [#261](https://github.com/PostHog/sdk-specs/pull/261) and
   [#249](https://github.com/PostHog/sdk-specs/pull/249) both name `posthog-rs` alongside the SDKs
   already in the matrix.
2. **posthog-kmp is in; posthog-unity is still out.** This item previously held both. kmp was
   settled out of cycle — an audit of tag 1.0.0 was merged to `main` on 2026-11-23 and this run kept
   it, so kmp is a thirteenth rotation slot and the question is closed. **posthog-unity** is
   unchanged: it appears only in `session-replay-privacy`
   ([#160](https://github.com/PostHog/sdk-specs/pull/160)) as an explicit named follow-up that does
   not implement the requirement yet. A single-spec remark is thinner evidence of in-scope status
   than an enumerated package surface, so it is still left out pending a decision.
3. **posthog-java's Traces row needs a direction, not just a fix.** It is scored ❌ because the
   capability applies and is unimplemented, but the JVM may reasonably take the position that
   applications bring their own OpenTelemetry SDK and PostHog only enriches it — which is what
   `PostHogContextSpanProcessor` does today. If that is the intent, it belongs in
   `openspec/specs/traces/spec.md` as an applicability carve-out rather than sitting as a permanent ❌.
4. **posthog-python's Shutdown row sits on an ambiguity.**
   [#135](https://github.com/PostHog/sdk-specs/pull/135)'s rules are conditioned on "Where `shutdown`
   takes or defaults to a timeout", and posthog-python's `shutdown()` takes none — but the
   requirement's acceptance scenarios are tagged `@both` and call shutdown *with* a timeout. Either
   the conditional makes them inapplicable to a no-timeout surface, or server SDKs must grow a timeout
   parameter. See [posthog-python.md#n11](posthog-python.md).

5. **The `mcp-analytics` applicability table is out of date in two places, and one of them changed a
   row's status.** It records posthog-ruby as "not yet" while `lib/posthog/mcp/` is a 3,798-line
   package that grew again this cycle; this run scored that package anyway and gave posthog-ruby a
   🟡 MCP Analytics row, which is a judgement call a maintainer may want to reverse to ➖ until the
   table is updated. **The 2026-11-30 run makes this harder to leave alone:** posthog-ruby now
   implements the spec's client-conversation-id table more completely than any SDK the table *does*
   list, so "not yet" is plainly wrong. Separately it lists `posthogmcp` and `posthogmcpsdk` for Go, where posthog-go
   now ships a third adapter, `posthogmcpgo` (1,137 lines, new this cycle). Neither is an SDK defect.
6. **Does a server SDK that stays on `/flags?v=2` keep scoring ➖ on Experiment Exposure
   indefinitely?** posthog-php, posthog-ruby and posthog-go all request `v=2`, and
   `openspec/specs/experiment-exposure/spec.md`'s applicability sentence says an SDK that does not
   read `v=4` records "sends no direct exposure" — so abstaining is conformant and all three score
   ➖. That is the conservative reading and this run took it. But it means three server SDKs cannot
   produce correct experiment analytics for a config version 2 flag and the matrix shows no gap for
   it. If `v=4` adoption is expected, the applicability sentence is the place to say so, and these
   rows become ❌ rather than ➖.

7. **Resolved 2026-11-30: the unreleased-branch problem.** This item previously flagged that
   posthog-ios, posthog-android and posthog-flutter were scored against unreleased majors, so their
   ✅ rows described code no user could install. All three have since shipped and been re-audited at
   released artifacts — posthog-android `android-v4.0.3`, posthog-ios `4.0.5`, posthog-flutter
   `6.0.0` — by the out-of-cycle audits `main` carries. Every row in the matrix now describes
   released code. Kept here as a record; no decision is needed unless it recurs.
8. **posthog-ruby's Get Remote Config Payload row shares `_request` with the flags endpoints, and
   the shape of the fix is a maintainer call.** The deviations recorded in
   [posthog-ruby.md#n23](posthog-ruby.md) — a `:status` key merged into the returned payload, a
   fabricated error hash for an empty body, a re-raise on transport failure — all come from a helper
   the flags endpoints also use and depend on. Fixing the remote-config row by changing `_request`
   would touch flag loading; fixing it with a separate request path duplicates a little transport
   code. This is an SDK design choice, not a spec question, but it is worth naming so the fix is not
   attempted the cheap way by accident.

9. **The `is-feature-enabled` "Surface variants" bullet for Ruby is stale, exactly as PHP's was.**
   [#258](https://github.com/PostHog/sdk-specs/pull/258) replaced PHP's bullet with the snapshot
   accessor that carries the default and named `$defaultValue`'s placement in the normative
   requirement. Ruby needs the same edit: its bullet still shows the deprecated
   `is_feature_enabled(key, distinct_id, …)` signature with no default, while the surface that
   actually satisfies the requirement is `evaluate_flags(...).enabled?(key, default_value:)`, shipped
   and verified this run. A reader checking Ruby against the contract reads the wrong surface. This
   is a one-line spec change of the same shape as #258 and is the only item in this list that is
   purely editorial. See [posthog-ruby.md#n14](posthog-ruby.md).
10. **The .NET bullet of the same requirement is now stale too, and the caller-default gap is
   down to one SDK.** posthog-dotnet shipped `FeatureFlagEvaluations.IsEnabled(key, defaultValue)`
   and meets the requirement, closing its ❌ this run — but `is-feature-enabled`'s "Surface
   variants" bullet for .NET still shows the deprecated
   `await IsFeatureEnabledAsync(featureKey, distinctId, options?)`, which takes no default. That is
   the same one-line editorial fix item 9 asks for on Ruby, and the same one
   [#258](https://github.com/PostHog/sdk-specs/pull/258) already made for PHP. **posthog-go is now
   the only SDK still failing the requirement itself** — that is SDK work, not spec work.
11. **New 2026-12-07: how should a correctly-abstaining SDK score on an opt-in capability?**
   `flag-rules-v2-local-evaluation` is opt-in by construction: its first requirement is that an SDK
   which does not meet the whole capability SHALL NOT send a `v` parameter, because the flags
   service protects such an SDK by leaving config version 2 flags out of the legacy feed.
   posthog-dotnet and posthog-go both do exactly that. This run scored both **🟡** — ✅ would reward
   doing nothing, ❌ would contradict the spec's own text — but the matrix has not had to make this
   call before, and the same question will arise on the seven server SDKs still to be scored. A
   maintainer deciding differently should say so once; the rows then move together.

## Pending initial audit

**None of the thirteen current in-scope SDKs.** posthog-kmp, the last entry here, was audited out of
cycle on 2026-11-23 at tag 1.0.0. **posthog-rs remains the only candidate**, and it is still a scope
decision rather than a backlog item: [#270](https://github.com/PostHog/sdk-specs/pull/270) added
Rust to `mcp-analytics`'s list of supported MCP SDKs, which is still the only contract that names a
posthog-rs surface. Nothing this cycle changed that.

## Queued for next run

This run audited **posthog-react-native**, **posthog-kmp** and **posthog-ruby** — the full per-run
cap. That leaves **ten SDKs queued**. Seven are now at or past the ~4-week window: posthog-php at
four weeks, posthog-js, posthog-go and posthog-dotnet at three, posthog-android, posthog-ios and
posthog-python at two.

**Every queued SDK owes the Session Replay Network Timing row**, new this cycle
([#319](https://github.com/PostHog/sdk-specs/pull/319)). It is a **real** call on posthog-android,
posthog-ios and posthog-flutter, and ➖ on posthog-js (the spec puts browser SDKs out of scope
because they read `PerformanceResourceTiming`, a different shape) and on every server SDK. The two
mobile natives are where the contract actually lives: this run scored two hybrid SDKs that wrap
them without being able to point at a scored delegate row, so both of those rows carry an explicit
"re-derive once the delegates are audited" caveat.

**Two spec-text re-scores are owed by every queued SDK**, both landed since most of them were last
read: **Setup**'s `superProperties` ([#245](https://github.com/PostHog/sdk-specs/pull/245)) — three
worked readings now exist (node, java, flutter 🟡) plus two more from this run — and, for server
SDKs, **Flag Definition Loader / Local Feature Flag Evaluator**'s project timezone
([#305](https://github.com/PostHog/sdk-specs/pull/305)), where posthog-node is the worked ✅ and
posthog-java and posthog-ruby the worked 🟡.

| SDK | Last-audited SHA | Last audited | Rows | Weeks since | Backfill needed |
|---|---|---|---|---|---|
| posthog-php | `0cb46803` | 2026-11-30 | 71 | 4 | +5 (Flag Rules V2 — real; App Actions ➖; Identity Resolution ➖; Workload Identity ➖; Network Timing ➖) — the largest remaining backfill, plus both re-scores above |
| posthog-js | `50475c91` | 2026-12-07 | 72 | 3 | +4 (App Actions ➖; Identity Resolution ➖; Workload Identity ➖; **Network Timing ➖** — browser SDKs are out of scope by name) — and it still owes the #312 re-score below |
| posthog-go | `e2b22ed2` | 2026-12-07 | 72 | 3 | +4 (same four as js) |
| posthog-dotnet | `11b3f838` | 2026-12-07 | 72 | 3 | +4 (same four as js) |
| posthog-android | `c76d7c52` | 2026-12-14 | 72 | 2 | +4 — and **two of the four are real scores**: App Actions (one of the two platforms the capability exists for) and **Network Timing**, where `PostHogOkHttpInterceptor` is the surface the spec writes out in full and PostHog/posthog-android#1105 is already a named divergence |
| posthog-ios | `0636edc3` | 2026-12-14 | 72 | 2 | +4 — same, and `captureAppIntent` is the App Actions signature the spec writes out in full; **Network Timing is real**, with two iOS divergences the spec names (the un-removed sample at `URLSessionInterceptor.swift:78-80`, and the manual wrappers' `optOut()` behavior) |
| posthog-python | `a9d7ff3e` | 2026-12-14 | 72 | 2 | +4 (App Actions ➖; Identity Resolution ➖; Workload Identity ➖; Network Timing ➖) — and the Flag Rules V2 correction below |
| posthog-flutter | `58cf4a61` | 2026-12-21 | 75 | 1 | +1 (**Network Timing — real**: the spec names `posthog_dio` and `posthog_http` as in scope and `Posthog().captureNetworkRequest` as out of it) — and it is owed a **full** slot, not a targeted one |
| posthog-node | `8d484afb` | 2026-12-21 | 75 | 1 | +1 (Network Timing ➖) |
| posthog-java | `802a7466` | 2026-12-21 | 75 | 1 | +1 (Network Timing ➖) |

Prioritized for upcoming runs:

1. **posthog-ios and posthog-android.** They now owe **two** real new rows each rather than one.
   App Actions still has zero non-➖ cells anywhere in the matrix, which remains the weakest spot in
   its contract coverage, and Session Replay Network Timing is a contract whose spec text is written
   almost entirely from these two codebases — three hybrid SDKs (React Native and KMP now, Flutter
   next run) carry rows that inherit statuses from them which no audit has established. They are
   also the two SDKs whose `$feature_flag_called` defect on the trigger-groups flag leg
   ([#312](https://github.com/PostHog/sdk-specs/pull/312)) is now visibly propagating: it is the
   sole reason posthog-kmp's new Trigger Groups row is 🟡 rather than ✅, and the sole reason
   posthog-react-native's is ✅ rather than matching them.
2. **posthog-php** — the oldest file at four weeks, the last one still at 71 rows, owing the largest
   backfill and a real Flag Rules V2 call. Five reference readings now exist for that capability
   (posthog-node ✅; posthog-java, posthog-go, posthog-dotnet and now posthog-ruby 🟡), so the call is
   well calibrated.
3. **posthog-js** — [#312](https://github.com/PostHog/sdk-specs/pull/312) lands on it exactly as it
   lands on the mobile SDKs, and the spec text cites `trigger-matching.ts`'s `_reportFlagCalled` as
   the call that must go. Its Session Replay Trigger Groups row is still ✅ and was scored before the
   reversal, so it is very likely 🟡 now. **This remains a known-stale ✅ in the matrix**, and it is
   now load-bearing: posthog-kmp's browser targets inherit it.
4. **posthog-python's Flag Rules V2 correction.** Its 🟡 was scored one day before
   [#305](https://github.com/PostHog/sdk-specs/pull/305) reversed the requirement it was scored
   against; the cell is very likely ✅ and is still the matrix's only known-wrong-on-spec-text score.
   It is a single read of one evaluator, not a slot.
5. **posthog-flutter** — one row short, but owed a full slot for the reason the previous run gave
   (six minor releases carried forward from 6.0.0). **posthog-kmp now owes the same**, more
   strongly: 68 of its 76 rows carry forward from 1.0.0 across five releases of raised pins.
6. **posthog-go, posthog-dotnet, posthog-node and posthog-java** — leave them to the backstop unless
   a spec change lands on them.

**Carried forward, unchanged by this run.** posthog-ios **Session Replay Privacy** still owes a
re-score against [#1124](https://github.com/PostHog/posthog-ios/pull/1124) and
[#1137](https://github.com/PostHog/posthog-ios/pull/1137); its row is 🟡 for an older SwiftUI
mask-precedence reason, so the masking fix alone would not move it. posthog-android still owes the
shared-core `$feature_flag_response: ""` re-score against
[#202](https://github.com/PostHog/sdk-specs/pull/202) that [posthog-java.md#n8](posthog-java.md)
found.

**Watch items that are not an SDK's fault.** Three spec surface bullets are stale against SDKs that
have moved. `is-feature-enabled`'s **.NET** bullet still shows the deprecated
`IsFeatureEnabledAsync(featureKey, distinctId, options?)` facade, and its **Ruby** bullet still
shows `is_feature_enabled(key, distinct_id, …)` with no default; both SDKs meet the requirement
through their snapshot accessor, and [#258](https://github.com/PostHog/sdk-specs/pull/258) did
exactly this fix for PHP. **New on 2026-12-28:** `session-replay-network-timing`'s applicability
paragraph describes posthog-kmp at 1.0.0 and is wrong in all three of its claims at 1.5.0 — see
"Needs a human (2026-12-28)".
