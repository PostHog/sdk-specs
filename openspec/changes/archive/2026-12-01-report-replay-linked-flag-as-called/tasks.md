## 1. Spec delta

- [x] 1.1 Sync the delta into `openspec/specs/session-replay-ingestion-controls/spec.md` ("Linked feature flag gating")
- [x] 1.2 Sync the delta into `openspec/specs/session-replay-trigger-groups/spec.md` ("Flag leg")

## 2. Hand edits outside requirement blocks (the delta carries requirements only)

- [x] 2.1 `session-replay-ingestion-controls/spec.md`, Behavior step 2 (line 40): replace "Where the SDK tracks feature-flag usage, evaluating the linked flag reports it as called." with a sentence that says evaluating the linked flag reports it as called through the ordinary flag-called path (see "Linked feature flag gating")
- [x] 2.2 `session-replay-ingestion-controls/spec.md`, Interactions, "feature flags" line (line 95): remove "where usage is tracked" and align it with 2.1
- [x] 2.3 `session-replay-trigger-groups/spec.md`: grep for any other sentence that says a flag leg sends no event, and fix it. A grep at 8520dc471e finds the claim only in "Flag leg" (lines 686-687, 697, 719-725)
- [x] 2.4 Purpose paragraphs of both specs: check that they do not say a flag read is silent. Add a clause only if one does. At 8520dc471e neither Purpose says so

## 3. Acceptance features

- [x] 3.1 `acceptance/private/session-replay-ingestion-controls.feature`, section "Linked feature flag gating": add scenarios "An enabled linked flag is reported as called", "A linked flag variant is reported with its value", "A disabled linked flag is reported with the value false", "Reloading flags with the same value sends no second event", "A disabled client-level feature flag event setting suppresses the report", "An absent linked flag sends no event"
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
