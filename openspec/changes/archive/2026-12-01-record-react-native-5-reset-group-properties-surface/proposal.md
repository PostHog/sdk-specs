## Why

posthog-react-native 5.0 adds `resetGroupPropertiesForFlags(groupType, reloadFeatureFlags?)`, which resets one group type's properties for flags and keeps the others, like posthog-ios and posthog-android. The `reset-group-properties-for-flags` surface row still lists only the 4.x all-groups form.

Source: PostHog/posthog-js branch `chore/rn-v5` (`.changeset/rn-v5.md` and `resetGroupPropertiesForFlags` in `packages/react-native/src/posthog-rn.ts`).

## What Changes

- `reset-group-properties-for-flags`: add the React Native 5.0 per-group overload to the surface variants, next to the 4.x form it keeps.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. The canonical signature and the per-group reset behavior already cover this overload; only the surface row changes.

## Impact

- **posthog-react-native 5.0**: matches. This should merge when 5.0 is released.
- Other SDKs: unaffected. No scenario changes.
