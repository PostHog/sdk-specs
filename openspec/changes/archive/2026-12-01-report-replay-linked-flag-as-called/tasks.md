## 1. Spec delta

- [x] 1.1 Sync the delta into `openspec/specs/session-replay-ingestion-controls/spec.md` ("Linked feature flag gating")
- [x] 1.2 Sync the delta into `openspec/specs/session-replay-trigger-groups/spec.md` ("Flag leg")

## 2. Hand edits outside requirement blocks (the delta carries requirements only)

- [x] 2.1 `session-replay-ingestion-controls/spec.md`, Behavior step 2 (line 40): replace "Where the SDK tracks feature-flag usage, evaluating the linked flag reports it as called." with a sentence that says evaluating the linked flag reports it as called through the ordinary flag-called path (see "Linked feature flag gating")
- [x] 2.2 `session-replay-ingestion-controls/spec.md`, Interactions, "feature flags" line (line 95): remove "where usage is tracked" and align it with 2.1
- [x] 2.3 `session-replay-trigger-groups/spec.md`: grep for any other sentence that says a flag leg sends no event, and fix it. A grep at 8520dc471e finds the claim only in "Flag leg" (lines 686-687, 697, 719-725)
- [x] 2.4 Purpose paragraphs of both specs: check that they do not say a flag read is silent. Add a clause only if one does. At 8520dc471e neither Purpose says so

## 3. Acceptance features

- [x] 3.1 `acceptance/private/session-replay-ingestion-controls.feature`, section "Linked feature flag gating": add scenarios "An enabled linked flag is reported as called", "A linked flag variant is reported with its value", "A disabled linked flag is reported with the value false", "A disabled client-level feature flag event setting suppresses the report", "An absent linked flag sends no event"
- [x] 3.2 `acceptance/private/session-replay-trigger-groups.feature`: no scenario asserts the old SHALL NOT, so nothing is replaced. Add, near "Group-level filters do not gate a flag leg" and "A flag leg follows the current flag value": "One group's flag leg is reported as called", "Two groups that name the same flag produce one report", "Two groups that name two flags produce one report each", "A disabled client-level feature flag event setting suppresses the flag leg report", "A flag leg with no value sends no event", "Repeated recording decisions send no further event", "The V1 linked flag is not reported under trigger groups"
- [x] 3.3 Reuse the step wording of `acceptance/public/evaluate-flags.feature` for the event assertions, or add one new step definition for "$feature_flag_called" with a response, and note it in the feature file
- [x] 3.4 Do not tag the new scenarios `@sdk:client` until an SDK adapter runs them end to end

## 4. Compliance notes

- [x] 4.1 grep both specs, `acceptance/` and `compliance/` for per-SDK compliance notes. The two replay specs and `acceptance/` carry none. `compliance/` carries the "Session Replay Ingestion Controls" row for each SDK, and no trigger-groups row
- [x] 4.2 Set the `compliance/` notes for posthog-js, posthog-ios, posthog-android and posthog-react-native as follows. posthog-js browser and posthog-js react-native: not compliant until their changes ship. posthog-ios and posthog-android: V1 compliant, V2 pending

## 5. Validation and archive

- [x] 5.1 Run `OPENSPEC_TELEMETRY=0 openspec validate report-replay-linked-flag-as-called --strict --no-interactive`
- [x] 5.2 Run `openspec validate --specs --strict --no-interactive` after the sync
- [x] 5.3 Archive the change under `openspec/changes/archive/`. `openspec archive` refuses a MODIFIED block that drops a scenario, and "Flag leg" replaces one, so tasks 1.1 and 1.2 synced the requirement blocks by hand and the archive ran with `--skip-specs`

## 6. Review fixes

- [x] 6.1 Add scenarios that can fail for the report after the first `/flags` response, the second event on a changed value, the quota-limited cached report, the mobile V1 exception, and a boolean value on a `{ flag, variant }` flag leg, with the same steps in the spec and the acceptance features
- [x] 6.2 Make "Flag leg" refer to the V1 rules and keep only the V2-only rules; drop the same-flag scenario, because the tracker dedupe hides it, and say so in the requirement and the feature file
- [x] 6.3 Reword the quota-limited satisfaction rule in both specs (Behavior step 2, error handling, "Linked feature flag gating", "Flag leg")
- [x] 6.4 Hybrid rule: the layer that owns the replay gating decision reports; state which switch for flag-called events governs the React Native native report (superseded by 6.11)
- [x] 6.5 Name the replay read as a deliberate exception to "A missing flag reports no value" in `feature-flag-called-tracker`
- [x] 6.6 Cover `@posthog/browser` next to posthog-js, and word the gate as "subject to the SDK's switch for flag-called events, where the SDK has one"
- [x] 6.7 Refresh the reference SHAs and lines; update the compliance notes for posthog-js, posthog-ios, posthog-android and posthog-react-native
- [x] 6.8 Add the MAY to skip the report during a failed or stale flags load to "Linked feature flag gating"; "Flag leg" inherits it through its reference; no scenario, because a MAY cannot fail
- [x] 6.9 Second review fixes: drop the same-value reload scenario (the tracker MAY clear its dedupe on reload), make the repeat-decision scenario able to fail, tag the flag-event-setting scenarios `@requires:flag_event_default`, name the gating owner in the hybrid rule and scenario, clarify step 9, the enablement gate, the failed-flag and quota-limited cases, fix citations, and mark the posthog-flutter row partial
- [x] 6.10 Final-pass fixes: scope the "Replay enablement gate" precondition so it does not cover the flag-called report (carried as a MODIFIED requirement), and drop the deleted dedupe scenario from the covering-tests note
- [x] 6.11 Third review, hybrid switch: the report is subject to the managed layer's client-level flag-called setting, which the managed layer passes to native; add a scenario for a disabled setting in a hybrid SDK; state the missing React Native pass-through as an implementation gap (superseded by 6.13: no setting crosses to native)
- [x] 6.12 Third review, exposure: separate config version 1 (exposure derived from the event) from config version 2 (the report follows "Experiment exposure trigger" in `experiment-exposure`)
- [x] 6.13 Fourth review, React Native: the JavaScript layer owns the V1 gating decision and reports the V1 linked flag; the embedded native SDK does not report the replay flags and no flag-called setting crosses to native; the missing report and the native skip are a gap tracked in compliance
- [x] 6.14 Fourth review, bootstrap: scope `$used_bootstrap_value: false` after the first `/flags` response to a bootstrapped flag and drop it from the first-response scenario
- [x] 6.15 Fourth review, mobile flag legs: report them also when the app has replay off locally, as an exception to "No group evaluation before replay is enabled or started" and to "Replay enablement gate"
- [x] 6.16 Merge PostHog/sdk-specs#258 into "Flag leg": keep its boolean-true rule and scenario, drop its SHALL NOT
- [x] 6.17 Fourth review, exposure: state the exposure for both config versions and the SDKs with no client-level switch
- [x] 6.18 Fourth review: record the posthog-ios cached-value gap, fix compliance history and citations, update the posthog-kmp n36 note
- [x] 6.19 Fourth review, acceptance: drop the step that attributes the report to a layer and "by either layer", and reuse the existing two-event step
- [x] 6.20 Fourth review, own report as a trigger: state that the SDK's own `$feature_flag_called` report satisfies an event trigger or event leg that names it; add a scenario for an `any` group with a `false` flag leg
- [x] 6.21 Fifth review: merge main after #274 (iOS score 43/15/1/11), add a V1 scenario for the own report satisfying an event trigger, and state the React Native plugin native pins in the hybrid rule
- [x] 6.22 Sixth review: drop the rule that the SDK's own `$feature_flag_called` report satisfies an event trigger or event leg (6.20, 6.21), with its scenarios, from this change; it can be proposed in its own change
