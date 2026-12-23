## Why

The `posthog-react-native` Android divergence note added in PostHog/sdk-specs#345 is too narrow in two places:

- It limits the mid-flight local flag flip to a JS reload or a project mismatch. An ordinary app start can also flip the flag, when app code or `AndroidManifest` early setup set PostHog up before the first JS `setup()`. Early setup does this only once JS has opted the project in on an earlier launch. A new JS client that replaces an earlier one for the same project can flip it too.
- It lists one explicit-stop ordering. The `posthog-android` note lists three, and React Native uses the same interceptor.

Source:

- PostHog/posthog-js `4afbf591b`, under `packages/react-native-plugin/android/src/main/java/com/posthogreactnativeplugin/`:
  - `PostHogNetworkForwardingInterceptor.kt:19` (the flag starts as `true`) and `:26` (the delegate is selected at request start)
  - `PosthogReactNativePluginModule.kt:304` and `:1291-1293` (adoption applies the JS option)
  - `PostHogEarlySetup.kt:136-142` (early setup waits for a stored JS opt-in)
  - `PosthogReactNativePluginModule.kt:188-191` and `:1162-1172` (a project mismatch, or a host mismatch on an instance the plugin set up, can only turn the flag off)
- PostHog/posthog-js `4afbf591b`, `packages/react-native/src/posthog-rn.ts:1222-1224` and `:3408-3410` (a new client for the same project takes over the native session, with or without `shutdown()` on the earlier one)
- PostHog/posthog-android `android-v4.4.2`:
  - `PostHogOkHttpInterceptor.kt:124-163` (gates at completion and at request start)
  - `PostHog.kt:3534-3550` (`stopSessionReplay()` does not change the lifecycle generation)
- Review: PostHog/sdk-specs#345 (discussion_r5034864333, discussion_r5034864345).

## What Changes

- `session-replay-network-timing`: names the cases that can flip the local flag mid-flight, points the explicit-stop note at the `posthog-android` divergence, and states which ordering PostHog/posthog-android#1105 describes.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-network-timing`: `posthog-react-native` Android known-divergence narrative.

## Impact

Not a breaking change. No normative requirement or scenario text changes. No SDK needs a change because of this edit.
