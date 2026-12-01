## Why

`on-feature-flags` names only browser and iOS as **error-aware** listeners, and the
`reload-feature-flags` Error handling names only iOS as passing `errorsLoading` to the reload
completion. posthog-android 4.0 and posthog-flutter 6.0 also do both, so the failed-load scenario's
error assertion skips two SDKs that ship the observable. Raised in review of
[sdk-specs#259](https://github.com/PostHog/sdk-specs/pull/259).

Source:

- posthog-android [`30b710d`](https://github.com/PostHog/posthog-android/tree/30b710d):
  `onFeatureFlags` listeners get `PostHogFeatureFlagsLoaded(flags, errorsLoading)` from
  `PostHog.notifyFeatureFlagsListeners()` (`posthog/src/main/java/com/posthog/PostHog.kt:287-297`).
  The `reloadFeatureFlags(onFeatureFlags)` completion gets it from
  `PostHogRemoteConfig.runOnFeatureFlagsCallbacks()`
  (`posthog/src/main/java/com/posthog/internal/PostHogRemoteConfig.kt:324-340`), or from
  `PostHog.notifyFeatureFlagsCallback()` (`PostHog.kt:2705-2715`) when the SDK is disabled or the
  distinct ID is blank. `MIGRATION.md` "Move the flags callback".
- posthog-flutter `main`: `PostHogFeatureFlagsLoaded.errorsLoading`
  (`posthog_flutter/lib/src/feature_flags_loaded.dart`), passed to `Posthog().onFeatureFlags()`
  listeners and returned by `reloadFeatureFlags()`; `MIGRATION.md` "Replace onFeatureFlags".

## What Changes

- `on-feature-flags`: add Android 4.0+ and Flutter 6.0+ to the error-aware listeners, and record
  the Android callback's `PostHogFeatureFlagsLoaded` payload in its surface variant.
- `reload-feature-flags`: Error handling records that Android 4.0+ passes the last known flags with
  `errorsLoading` to the reload completion, and that Flutter 6.0+ resolves `reloadFeatureFlags()`
  with them.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `on-feature-flags`: surface and behavior narrative.
- `reload-feature-flags`: Error handling narrative.

## Impact

Not a breaking change. No requirement or scenario text changes.

- **posthog-android 4.0** and **posthog-flutter 6.0** already report `errorsLoading: true` with the
  last known flags on a failed load, so the failed-load scenario's error assertion now applies to
  them and they conform. Quota-limited responses stay outside the scenario (Android reports
  `errorsLoading: false` for them).
- Other SDKs: unaffected.
