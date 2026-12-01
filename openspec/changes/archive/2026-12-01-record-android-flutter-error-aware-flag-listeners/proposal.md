## Why

`on-feature-flags` names only browser and iOS as **error-aware** listeners, and the
`reload-feature-flags` Error handling names only iOS as passing `errorsLoading` to the reload
completion. posthog-android 4.0 and posthog-flutter 6.0 also do both, so the failed-load scenario's
error assertion skips two SDKs that ship the observable. Raised in review of
[sdk-specs#259](https://github.com/PostHog/sdk-specs/pull/259).

Source:

- posthog-android `main`: `PostHog.notifyFeatureFlagsListeners()` builds
  `PostHogFeatureFlagsLoaded(flags, errorsLoading)` for listeners and the reload completion
  (`posthog/src/main/java/com/posthog/PostHog.kt:258-291`); `MIGRATION.md` "Move the flags callback".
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
