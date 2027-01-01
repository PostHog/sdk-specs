## Why

Nothing in the specs says what happens to the group-properties-for-flags cache when an app moves
to a different group of the same type. `group` step 6 only says SDKs "commonly store provided
`groupProperties`" there, and `set-group-properties-for-flags` describes the cache as additive and
cleared by `reset()` or `resetGroupPropertiesForFlags(...)`.

With that silence, the obvious implementation is wrong:

```js
posthog.group('company', 'company-a', { plan: 'enterprise' })
posthog.group('company', 'company-b')
// /flags sends groups.company = 'company-b' with group_properties.company = { plan: 'enterprise' }
```

Group-targeted flags are then evaluated for the new group using the previous group's properties.
[PostHog/posthog-js#6146](https://github.com/PostHog/posthog-js/pull/6146) fixed this in
`@posthog/core` (posthog-react-native, posthog-js-lite); posthog-js browser already did it.
posthog-ios, posthog-android and the SDKs that wrap them still carry the stale properties over.

## What Changes

- One new `group` requirement, **Replacing a group's key drops that group type's cached flag
  properties**: when `group(...)` replaces a stored key for a group type with a different key, the
  SDK removes that type's group-properties-for-flags entries before the flag reload; other group
  types keep theirs; properties supplied on the same call are written after the removal; keys are
  compared by their canonical string form, so `42` and `"42"` are the same group.
- The winner where SDKs diverge on the **first** `group(...)` call for a type is the core
  behavior: keep the cache, so properties set through `setGroupPropertiesForFlags(...)` before the
  first `group(...)` call still reach the first flag request. posthog-js browser clears there too
  and is recorded as the divergence.
- The removal is scoped to the public `group(...)` entry point, not to an internal `$groups`
  merge helper that an event-scoped `capture(...)` or `identify(...)` also goes through.
- Prose updates: `group` Behavior step 6 and Lifecycle behavior, and the
  `set-group-properties-for-flags` Lifecycle behavior and Interactions lines that mention
  `group(...)` feeding the cache.
- `acceptance/public/group.feature` gains the replaced-key, other-type, numeric-key and
  first-call scenarios. They stay on the descriptive `@client` tag; no adapter binds the group
  property steps end to end yet.

## Reference mapping

posthog-js `origin/main` `7ce7ce22d716b1508ff5fa9b43da7ab02c7d1a21`:

- `packages/core/src/posthog-core.ts`, `group()`: removes the group type's persisted
  `GroupProperties` when `String(previousKey) !== String(groupKey)`, before `groups()` reloads
  flags (PostHog/posthog-js#6146, merged 2026-12-15).
- `packages/browser/src/posthog-core.ts:3889-3892`: `resetGroupPropertiesForFlags(groupType)`
  whenever `existingGroups[groupType] !== groupKey`, which also fires on the first call.
- posthog-ios `PostHog/PostHogSDK.swift`, `group(type:key:groupProperties:options:)` →
  `setGroupPropertiesForFlagsIfNeeded`: merge only, no removal.

Covering tests: posthog-js `packages/core/src/__tests__/posthog.groups.spec.ts`.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `group`: one added requirement.

## Non-goals

- Changing `resetGroupPropertiesForFlags(...)`, `reset()`, or the additive merge semantics of
  `setGroupPropertiesForFlags(...)`.
- Changing when `$groupidentify` is emitted or when flags reload.
- Scoring per-SDK compliance for this requirement; posthog-ios, posthog-android and their wrappers
  are known not to conform yet.
