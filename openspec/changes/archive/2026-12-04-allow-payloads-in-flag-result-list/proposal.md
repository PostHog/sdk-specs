## Why

posthog-ios 4.0, posthog-android 4.0, posthog_flutter 6.0 and posthog-react-native 5.0 read all
flags with `getAllFeatureFlags()`, which returns one result object per flag (key, enabled, variant,
payload). The Surface variants already record that shape, but Behavior step 4 still says the API
returns no payloads. Every SDK that uses the recorded shape breaks step 4, so the compliance files
score them 🟡 on a shape the spec itself names.

## What Changes

- `get-feature-flags`: a key → value map still leaves payloads out. A flag result list carries each
  flag's payload in its entry, as `get-feature-flag-result` does, and conforms in place of the map.
  Purpose, the Payloads row and client Behavior step 4 say the same.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `get-feature-flags`: **Canonical get-feature-flags behavior**

## Impact

- No SDK has to change. No scenario changes.
- Compliance: posthog-ios and posthog-react-native move to ✅ on Get Feature Flags. posthog-android,
  posthog_flutter and posthog-kmp stay 🟡 on gaps of their own.
