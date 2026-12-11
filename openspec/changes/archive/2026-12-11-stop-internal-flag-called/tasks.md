## 1. Spec delta

- [x] 1.1 Sync the delta into `openspec/specs/surveys/spec.md` (rename plus "Survey eligibility flag reads emit no usage event")
- [x] 1.2 Sync the delta into `openspec/specs/session-replay-ingestion-controls/spec.md` ("Replay enablement gate", "Linked feature flag gating", "Hybrid (multi-layer) SDK ingestion controls")
- [x] 1.3 Sync the delta into `openspec/specs/session-replay-trigger-groups/spec.md` ("Flag leg", "No group evaluation before replay is enabled or started")

`openspec archive` refuses a MODIFIED block that drops a scenario, so sync the requirement blocks by hand and archive with `--skip-specs`, as the archived change did.

## 2. Hand edits outside requirement blocks (the delta carries requirements only)

- [x] 2.1 `session-replay-ingestion-controls/spec.md`, Behavior step 1: drop "posthog-ios and posthog-android still evaluate and report the linked flag when the app has replay off locally" or reword it to evaluation only
- [x] 2.2 `session-replay-ingestion-controls/spec.md`, Behavior step 2: remove "Evaluating the linked flag reports it as called through the ordinary flag-called path"; say the read sends no `$feature_flag_called`
- [x] 2.3 `session-replay-ingestion-controls/spec.md`, Behavior step 9: "The linked flag and flag leg reports go through the SDK's ordinary flag-called path" becomes "The linked flag and flag leg reads send no `$feature_flag_called`"
- [x] 2.4 `session-replay-ingestion-controls/spec.md`, Interactions, "feature flags" line: remove "evaluating the linked flag reports the flag as called through the ordinary flag-called path"
- [x] 2.5 `surveys/spec.md` line 554 and the scenario near line 593: no change expected; re-read after the sync
- [x] 2.6 Grep `openspec/specs/` for "Survey targeting flag reads", "reported as called" and "report each flag" and fix every hit, including cross-references in `feature-flag-called-tracker` and `experiment-exposure` (a grep at 9b4b6c8 finds no replay text in either)

## 3. Acceptance features

- [x] 3.1 `acceptance/private/session-replay-ingestion-controls.feature`: replace the "Linked flag reported as called" block with "Linked flag sends no usage event" (enabled, variant, false, flags response, application read) and the four hybrid report scenarios with two no-event scenarios; keep the quota-limited scenario as a no-send scenario (also added to the spec); drop the bootstrap, setting-off, absent-flag and mobile V1 exception scenarios
- [x] 3.2 `acceptance/private/session-replay-trigger-groups.feature`: replace "Flag leg reported as called" with no-event scenarios (one group, variant leg with a boolean value, two groups, mobile with replay off, application read); drop the setting-off, no-value, repeated-decision and V1 `linkedFlag` scenarios
- [x] 3.3 Reuse "get feature flag ... is called" from `acceptance/private/feature-flag-called-tracker.feature` for the application read; notes in both features list the steps no adapter binds yet
- [x] 3.4 The scenarios stay without `@sdk:client` until an adapter runs them end to end
- [x] 3.5 `acceptance/private/surveys.feature` has no flag-called scenario. Decided at the sync: not added; the spec carries the scenarios and no adapter binds the survey steps yet

## 4. Compliance notes (finish step; not edited in this change)

- [x] 4.1 `compliance/posthog-js.md` (session replay ingestion controls note near line 249-251, and the surveys row): the replay report added by #286 is to be removed; surveys read silent for every key. Not compliant until the pending posthog-js change ships
- [x] 4.2 `compliance/posthog-ios.md` (row 60, and the surveys note) and `compliance/posthog-android.md` (lines 795-803 linked flag report; line 917 survey prefix pass for #181): native stops reporting the V1 linked flag; the V2 flag-leg report is no longer pending; survey eligibility reads become silent for every key
- [x] 4.3 `compliance/posthog-react-native.md` (rows near 108 and 406-407): drop the JavaScript report and native skip gap
- [x] 4.4 `compliance/posthog-flutter.md` (row 53) and `compliance/posthog-kmp.md` (n36 note near 372): drop the linked flag report wording; surveys follow the native SDK
- [x] 4.5 `compliance/README.md`: #286 touched only the posthog-ios and posthog-flutter score rows; left unchanged per 4.6
- [x] 4.6 Do not edit per-SDK scores in this change; they are re-scored when the SDK changes ship

## 5. Validation and archive

- [x] 5.1 Run `openspec validate stop-internal-flag-called --strict --no-interactive`
- [x] 5.2 Run `openspec validate --specs --strict --no-interactive` after the sync
- [x] 5.3 Archive the change under `openspec/changes/archive/` with `--skip-specs`
- [ ] 5.4 Link the final posthog-js PR in the proposal reference once it exists, and replace the pending posthog-js lines with the merged SHA (PR links added: [PostHog/posthog-js#6172](https://github.com/PostHog/posthog-js/pull/6172), [PostHog/posthog-ios#1203](https://github.com/PostHog/posthog-ios/pull/1203), [PostHog/posthog-android#1061](https://github.com/PostHog/posthog-android/pull/1061); merged SHAs pending)
