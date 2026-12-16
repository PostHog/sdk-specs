## Why

`$feature_flag_called` is deduped once per flag value, and on web the dedupe persists across page loads. An SDK-internal read that sends the event spends that slot. A later read by the application then sends nothing, and an experiment that derives exposure from the event counts users the application never exposed (https://github.com/PostHog/posthog-js/issues/6138).

The experiments team decided to stop internal reads at the source, with no marker property or separate event. Two internal reads are affected:

- Survey eligibility reads. The spec silences only the `survey-targeting-` prefix and the variant read, and requires an event for every other key.
- Session replay reads. The change `report-replay-linked-flag-as-called` (PostHog/sdk-specs#286) made the replay linked flag (V1) and the trigger group flag legs (V2) send the event.

Cost, accepted: a flag that is read only by surveys or replay has no usage event, so its flag usage (last called) goes blank.

## What Changes

- **Surveys.** "Survey targeting flag reads emit no usage event" becomes "Survey eligibility flag reads emit no usage event" (renamed).
  - Every eligibility read (linked flag, targeting flag, internal targeting flag, `feature_flag_keys` entry) SHALL NOT send `$feature_flag_called`, whatever the key prefix. The variant read stays silent.
  - The read SHALL NOT mark the tracker dedupe, and the SDK SHALL NOT send a marker or a separate event.
  - The application's own read of the same flag still sends its event.
  - Scenarios: the ordinary linked flag, the legacy-prefix key and the variant read now expect no event; a new `feature_flag_keys` scenario; a new scenario that the application read still sends one event; the disabled-setting scenario now checks the application read.
- **Session replay V1 (session-replay-ingestion-controls), "Linked feature flag gating".** Evaluating the linked flag SHALL NOT send `$feature_flag_called`. The report rules of #286 are removed: the ordinary-path report, the value and no-value rules, the report order, the second event on a changed value, the `reset()` SHOULD, the stale-load MAY, the mobile V1 exception and the experiment-exposure paragraph. The scenarios that asserted an event assert no event, and one scenario keeps the application read.
- **Replay enablement gate.** The exception for the flag-called report is removed.
- **Hybrid SDKs (session-replay-ingestion-controls).** "Exactly one layer SHALL report each replay flag as called" becomes "No layer SHALL report a replay flag as called". The React Native JavaScript report and the native skip are gone. The four report scenarios become two no-event scenarios.
- **Session replay V2 (session-replay-trigger-groups).** "Flag leg" SHALL NOT send the event, for each flag a group names. The report scenarios become no-event scenarios, plus one that keeps the application read. "No group evaluation before replay is enabled or started" drops the flag-called carve-out for posthog-ios and posthog-android.
- **Acceptance features.** The two replay features and their notes change to match (done in this change). `surveys.feature` has no flag-called scenario.

## Reference mapping

The reference implementation is posthog-js; its change is [PostHog/posthog-js#6172](https://github.com/PostHog/posthog-js/pull/6172) (open, not merged). The spec change is [PostHog/sdk-specs#312](https://github.com/PostHog/sdk-specs/pull/312). Current posthog-js `origin/main` `90117b1089d96f13183540e1c1f7664a7c6800ba`, lines that will change:

- `packages/browser-common/src/surveys-renderer.tsx:807-809`: the eligibility read passes `send_event: !flagKey.startsWith(SURVEY_TARGETING_FLAG_PREFIX)`. `:812`: the variant read already passes `send_event: false`.
- `packages/browser-common/src/replay/trigger-matching.ts:530` calls `_reportFlagCalled`; `:572-588` defines it and reads the flag with `getFeatureFlag(flag)`, which sends the event.
- Tests that assert the old behavior: `packages/browser-common/tests/surveys-integration.spec.ts:975`, `:1014`, `:1021` (each asserts `send_event: true`).

The posthog-ios and posthog-android replay report lines come from the archived change and were not re-read here. The decision itself is not taken from SDK code: it follows the experiments team call on posthog-js#6138.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `surveys`: "Survey targeting flag reads emit no usage event" is renamed and tightened.
- `session-replay-ingestion-controls`: "Replay enablement gate", "Linked feature flag gating", "Hybrid (multi-layer) SDK ingestion controls".
- `session-replay-trigger-groups`: "Flag leg", "No group evaluation before replay is enabled or started".

## Impact

- posthog-js (browser and react-native) and `@posthog/browser`: [PostHog/posthog-js#6172](https://github.com/PostHog/posthog-js/pull/6172) removes the replay report and silences every survey eligibility read. Until it ships they do not conform. Applications with a survey or replay linked flag stop sending one extra `$feature_flag_called` per flag value.
- posthog-ios and posthog-android: stop reporting the V1 linked flag ([PostHog/posthog-ios#1203](https://github.com/PostHog/posthog-ios/pull/1203), [PostHog/posthog-android#1061](https://github.com/PostHog/posthog-android/pull/1061)), and never ship the flag-leg report that #286 asked for. The survey prefix rule on posthog-android needs the same change.
- posthog-react-native: the JavaScript report that shipped in 5.2.0 ([PostHog/posthog-js#6026](https://github.com/PostHog/posthog-js/pull/6026)) is removed by [PostHog/posthog-js#6172](https://github.com/PostHog/posthog-js/pull/6172); the native report must stop.
- Wrapper SDKs (posthog-flutter, posthog-kmp) follow the native SDKs they embed.
- Flag usage in the PostHog app (last called) is blank for a flag that only surveys or replay read.
