## Why

A project that gates session replay behind a feature flag expects the usage data of that flag to show that the flag was evaluated. Today the spec does not make that report firm.

- Mobile SDKs have reported the V1 linked flag as called since PostHog/posthog-android#431 and PostHog/posthog-ios#514.
- Web does not report it.
- "Linked feature flag gating" says "where the SDK tracks feature-flag usage", and no scenario asserts the event.
- V2 trigger groups were specified as "SHALL NOT capture `$feature_flag_called`" in PostHog/sdk-specs#235. That decision is reversed.

## What Changes

- **V1, "Linked feature flag gating" (session-replay-ingestion-controls).** Evaluating the linked flag SHALL report the flag as called through the SDK's ordinary flag-called path. The `feature-flag-called-tracker` dedupe, the client-level feature flag event setting (where the SDK has one) and the event shape apply unchanged.
  - A flag with a value (`true`, `false`, or a variant) is reported with that value.
  - A flag with no value (absent, failed) sends no event from this read. A quota-limited response is not a no-value case: iOS and Android report the cached value.
  - No flag key is skipped: a linked flag is a customer flag.
  - The SDK reports where it evaluates the linked flag, not on each recording decision. The requirement lists where each SDK evaluates it.
  - The report runs after the `/flags` response state is committed. A report before the first `/flags` response can carry a cached or bootstrapped value, and a changed value then sends a second event.
  - An SDK that reports several flags in one pass SHOULD stop the pass when `reset()` made the load stale.
  - Known exception: mobile V1 sends nothing for a `{ flag, variant }` linked flag with a boolean value.
  - The event counts as an experiment exposure for an experiment on the linked flag. The browser also sends `$experiment_exposure` for an experiment split.
  - New scenarios: enabled flag, variant value, `false` value, reload with the same value, setting off, absent flag.
- **Hybrid SDKs (session-replay-ingestion-controls).** Exactly one layer reports each evaluation. In posthog-react-native, native reports V1 and the JavaScript layer reports V2 flag legs.
- **V2, "Flag leg" (session-replay-trigger-groups).** The "SHALL NOT capture `$feature_flag_called`" sentence is reversed. The SDK SHALL report each flag that a group's flag leg names, by the same rules as V1.
  - One report per flag, not one per group. Several groups that name the same flag give one report per evaluation, and the tracker dedupe then applies.
  - iOS and Android report flag legs on each path where they report the V1 linked flag: the cached config at start-up, the remote config, and the `/flags` response.
  - The V1 `linkedFlag` is still not applied under trigger groups, and the SDK does not report it.
  - The scenario "Evaluating a flag leg captures no $feature_flag_called event" is replaced by scenarios for one group, two groups with the same flag, two groups with two flags, the setting off, a flag with no value, repeated decisions, and the ignored V1 `linkedFlag`.

## Reference mapping

The reference for this behavior is not posthog-js. posthog-js `origin/main` `4d7ccd3bebd5a4ab8c05d17370df3ce4f942c528` sends no event when it evaluates a linked flag or a flag leg (`packages/browser-common/src/replay/trigger-matching.ts:477-501`). The spec treats this as a gap in posthog-js, by decision.

- **V1 reference:** posthog-ios `origin/main` `b31b041e2b91f6a2109eed183ec7c6cd04abcc19`, `PostHog/PostHogRemoteConfig.swift:402-456`. Tests: `PostHogTests/PostHogRemoteConfigTest.swift:723` (boolean), `:797` (variant), `:936` (setting disabled).
- **V1 reference:** posthog-android `origin/main` `30b710d632c0d508bf6a57a3c0741748d25af940`, `posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:238-295`. Tests: `posthog/src/test/java/com/posthog/PostHogTest.kt:5520` (event sent, assertion `:5566`), `:5672` (setting disabled), `posthog/src/test/java/com/posthog/internal/PostHogRemoteConfigTest.kt:4531` (quota-limited response).
- **Report order:** PostHog/posthog-ios#1140 (merge `48072ee9`, released in 4.2.3, tests `PostHogRemoteConfigTest.swift:824`, `:873`, `:903`) and PostHog/posthog-android#1013 (merge `faf16573`, test `PostHogBootstrapTest.kt:561`).
- **Decision-based parts of V1:** the dedupe, the `false` value, the absent flag and the `reset()` rule for a pass over several flags have no merged test.
- **V2:** decision-based. No merged SDK code ships the flag leg report yet, and no test covers it.
- **Hybrid:** decision-based.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-ingestion-controls`: "Linked feature flag gating" makes the report firm and adds scenarios. "Hybrid (multi-layer) SDK ingestion controls" names the layer that reports.
- `session-replay-trigger-groups`: "Flag leg" reverses SHALL NOT and replaces one scenario.

## Impact

- posthog-js (browser and react-native) does not conform until its change ships. A browser with a linked flag sends one more `$feature_flag_called` event per identity and value.
- posthog-ios and posthog-android conform to V1 and need a change for V2.
- Wrapper SDKs (posthog-flutter, posthog-kmp) follow the native SDKs they embed.
