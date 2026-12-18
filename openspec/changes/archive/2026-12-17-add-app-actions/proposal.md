## Why

Siri, Shortcuts, Spotlight, Gemini and other agents run a mobile app's actions through iOS App Intents and Android App Functions, usually without opening its UI. None of those runs reach PostHog today. posthog-ios and posthog-android are adding one shared event for them, and no spec says what that event is called, which properties it carries, or what they mean. Event and property names can't be changed cheaply once released, so the contract belongs here before a third SDK adds its own.

## What Changes

- A new capability, `app-actions`:
  - A public wrapper around the body of one app action, named for the platform feature: `captureAppIntent` on iOS, `captureAppFunction` on Android.
  - One `$app_action_invoked` event per run, followed by a flush.
  - The required `$app_action_*` properties, and the optional ones only one platform can fill.
  - `error` and `cancelled` are separate outcomes, and only `error` sets `$app_action_is_error`.
  - Parameter values are sent only when the developer passes them.
  - The wrapper never changes what the action returns or throws, and warns when it runs before setup.
- Acceptance: a new `acceptance/public/app-actions.feature`.

No breaking change. No SDK has released this event.

## Capabilities

### New Capabilities

- `app-actions`: the wrapper, the `$app_action_invoked` event and its `$app_action_*` properties.

### Modified Capabilities

None.

## Impact

- Specs and acceptance features only. No SDK code changes in this repository.
- Implementations: PostHog/posthog-ios#1199 and PostHog/posthog-android#1055.
- Flutter and React Native add no wrapper of their own. They need the native SDK set up before the system runs an action: PostHog/posthog-flutter#777 and PostHog/posthog-js#6162.
