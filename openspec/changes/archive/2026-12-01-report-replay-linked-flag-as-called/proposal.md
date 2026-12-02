## Why

A project that gates session replay behind a feature flag expects the usage data of that flag to show that the flag was evaluated. Today the spec does not make that report firm.

- Mobile SDKs have reported the V1 linked flag as called since PostHog/posthog-android#431 and PostHog/posthog-ios#514.
- Web does not report it.
- "Linked feature flag gating" says "where the SDK tracks feature-flag usage", and no scenario asserts the event.
- V2 trigger groups were specified as "SHALL NOT capture `$feature_flag_called`" in PostHog/sdk-specs#235. That decision is reversed.

## What Changes

- **V1, "Linked feature flag gating" (session-replay-ingestion-controls).** Evaluating the linked flag SHALL report the flag as called through the SDK's ordinary flag-called path, subject to the SDK's switch for flag-called events, where the SDK has one. The `feature-flag-called-tracker` dedupe and the event shape apply unchanged.
  - A flag with a value (`true`, `false`, or a variant) is reported with that value.
  - A flag with no value (absent, failed) sends no event from this read. This is a deliberate exception to "A missing flag reports no value" in `feature-flag-called-tracker`.
  - A quota-limited response is not a separate case: an SDK that keeps its cached flags on that response evaluates and reports the cached value, and the satisfaction rules now say so.
  - No flag key is skipped: a linked flag is a customer flag.
  - The SDK reports where it evaluates the linked flag, not on each recording decision. The requirement lists where each SDK evaluates it.
  - The report runs after the `/flags` response state is committed. A report before the first `/flags` response can carry a cached or bootstrapped value, and a changed value then sends a second event.
  - An SDK that reports several flags in one pass SHOULD stop the pass when `reset()` made the load stale.
  - An SDK MAY skip the report while its latest flags load failed or its flag cache is stale by its cache lifetime setting; the report then follows the next successful load. This keeps a read in a flags callback from starting a flags reload. Decision-based: posthog-js `origin/main` has the stale rule (`packages/browser-common/src/feature-flags.ts:802-809`, stale read returns `undefined` at `:1579-1581`) but not the replay report. No scenario, because both outcomes conform.
  - Known exception: mobile V1 sends nothing for a `{ flag, variant }` linked flag with a boolean value.
  - For a config version 1 flag, ingestion derives the experiment exposure from the event, so the report exposes the user to an experiment on the linked flag. For a config version 2 flag, the report is a tracked read and follows "Experiment exposure trigger" in `experiment-exposure` unchanged.
  - New scenarios: enabled flag, variant value, `false` value, the report after the first `/flags` response, a changed value, a quota-limited response, setting off, absent flag, and the mobile V1 exception.
  - Both browser products, posthog-js and `@posthog/browser`, report. `@posthog/browser` has no SDK-wide switch for flag-called events.
- **Hybrid SDKs (session-replay-ingestion-controls).** The layer that owns the replay gating decision reports, and exactly one layer reports. In posthog-react-native, native reports V1 and the JavaScript layer reports V2 flag legs while replay is on in that layer. The report is subject to the client-level flag-called setting of the managed layer, which SHALL pass its resolved setting to the native SDK before native applies the replay config, so a disabled setting stops the native report too. Today the JavaScript layer does not pass its `sendFeatureFlagEvent` option to native, so native keeps its default of on; this is an implementation gap, tracked in compliance. A new scenario covers the disabled setting.
- **Third review, hybrid switch (session-replay-ingestion-controls).** The hybrid rule no longer states the current React Native behavior as the rule. It follows "Client-level feature flag event default" in `feature-flag-called-tracker`: the managed layer passes its setting to native, and the missing pass-through is a gap tracked in the compliance note.
- **Third review, exposure (session-replay-ingestion-controls).** "Linked feature flag gating" separates config version 1, where ingestion derives the exposure from the event, from config version 2, where the report follows "Experiment exposure trigger" in `experiment-exposure`, and drops the browser-only `$experiment_exposure` sentence.
- **Behavior steps (session-replay-ingestion-controls).** Step 1 says that iOS and Android still report the linked flag when the app has replay off locally. Step 2 and the error-handling list use the new quota-limited wording.
- **V2, "Flag leg" (session-replay-trigger-groups).** The "SHALL NOT capture `$feature_flag_called`" sentence is reversed. The SDK SHALL report each flag that a group's flag leg names, by the V1 rules, which the requirement refers to instead of restating them.
  - One report per flag, not one per group. Events cannot show this, because the tracker dedupe collapses a repeated report of one value, so no scenario covers it.
  - A `{ flag, variant }` leg whose flag has a boolean value is reported with that value: the mobile V1 exception does not apply.
  - iOS and Android report flag legs on each path where they report the V1 linked flag: the cached config at start-up, the remote config, and the `/flags` response. As for V1, the report at start-up sends nothing on posthog-ios and posthog-android.
  - The V1 `linkedFlag` is still not applied under trigger groups, and the SDK does not report it.
  - The scenario "Evaluating a flag leg captures no $feature_flag_called event" is replaced by scenarios for one group, a variant leg with a boolean value, two groups with two flags, the setting off, a flag with no value, repeated decisions, and the ignored V1 `linkedFlag`.

## Reference mapping

The reference for this behavior is not posthog-js. posthog-js `origin/main` `66c908867a1d6ed86448c9f749360892df3756b1` sends no event when it evaluates a linked flag or a flag leg (`packages/browser-common/src/replay/trigger-matching.ts:477-501`), and no code under its replay folders calls `getFeatureFlag` or `isFeatureEnabled`. `@posthog/browser` runs the same matcher (`packages/browser-next/src/products/session-recording/recorder.ts:208`, `:304-305`). The spec treats this as a gap in posthog-js, by decision.

- **V1 reference:** posthog-ios `origin/main` `c9f13f9d6444035811b0f03eb6ee732c92c9dfe9`, `PostHog/PostHogRemoteConfig.swift:402-456`. Tests: `PostHogTests/PostHogRemoteConfigTest.swift:723` (boolean), `:797` (variant), `:936` (setting disabled).
- **V1 reference:** posthog-android `origin/main` `9655a57226aa2ce2ec8d7c5663e19cc6c98c5db5`, `posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:238-295`. Tests: `posthog/src/test/java/com/posthog/PostHogTest.kt:5520` (event sent, assertion `:5566`), `:5672` (setting disabled), `posthog/src/test/java/com/posthog/internal/PostHogRemoteConfigTest.kt:4531` (quota-limited response).
- **Report order:** PostHog/posthog-ios#1140 (merge `48072ee9`, released in 4.2.3, tests `PostHogRemoteConfigTest.swift:824`, `:873`, `:903`) and PostHog/posthog-android#1013 (merge `faf16573`, test `PostHogBootstrapTest.kt:561`).
- **Decision-based parts of V1:** the dedupe, the `false` value, the absent flag and the `reset()` rule for a pass over several flags have no merged test.
- **V2:** decision-based. No merged SDK code ships the flag leg report yet, and no test covers it.
- **Hybrid:** decision-based. The native setting fact comes from posthog-js `packages/react-native/src/posthog-rn.ts:3834-3853` at `66c908867a` and PostHog/posthog-react-native-session-replay `985f4e442733afa2f1a08bbd0a6347db7cf51716` (`ios/PosthogReactNativeSessionReplay.swift:34`, `android/src/main/java/com/posthogreactnativesessionreplay/PosthogReactNativeSessionReplayModule.kt:81-104`).

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-ingestion-controls`: "Linked feature flag gating" makes the report firm and adds scenarios. "Hybrid (multi-layer) SDK ingestion controls" names the layer that reports. "Replay enablement gate" scopes its precondition to recording, so it does not stop the report.
- `session-replay-trigger-groups`: "Flag leg" reverses SHALL NOT and replaces one scenario.

## Impact

- posthog-js (browser and react-native) and `@posthog/browser` do not conform until their changes ship. A browser with a linked flag sends one more `$feature_flag_called` event per identity and value.
- posthog-react-native must pass `sendFeatureFlagEvent` to the native SDK before native applies the replay config.
- posthog-ios and posthog-android conform to V1 and need a change for V2.
- Wrapper SDKs (posthog-flutter, posthog-kmp) follow the native SDKs they embed.
