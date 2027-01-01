## ADDED Requirements

### Requirement: Replacing a group's key drops that group type's cached flag properties

When `group(groupType, groupKey, ...)` replaces a key already stored for `groupType` with a
different key, the SDK SHALL remove that group type's entries from the group-properties-for-flags
cache before it reloads feature flags. The cached properties describe the group that was left, so
without the removal the next `/flags` request sends the new group key together with the previous
group's properties, and group-targeted flags are evaluated against a group the user is no longer
in.

The removal is scoped:

- Only the replaced group type's entries SHALL be removed. Every other group type keeps its cached
  properties.
- Properties supplied on the same `group(...)` call SHALL be written after the removal, so they
  reach the flag reload.
- Group keys SHALL be compared by the canonical string form the SDK would send to `/flags`, so
  `42` followed by `"42"` is the same group and keeps its properties.

Storing a key for a group type that has none SHALL NOT drop the cache. Properties set through
`setGroupPropertiesForFlags(...)` before the first `group(...)` call for that type therefore reach
the first flag request that follows. (posthog-js browser currently also clears on this first call,
which loses those properties; it is the SDK that diverges from this contract.)

The removal belongs to the public `group(...)` entry point. Where an SDK reuses an internal
"merge into the `$groups` map" helper to attach `$groups` to a single `capture(...)` or
`identify(...)` event, that helper SHALL NOT remove cached properties, because such a call does not
change ambient group membership.

An SDK that does not keep a persistent group-properties-for-flags cache, including server SDKs that
take group properties per flag call, has nothing to remove and conforms trivially.

Reference: posthog-js `origin/main` `7ce7ce22d716b1508ff5fa9b43da7ab02c7d1a21`.
`packages/core/src/posthog-core.ts` `group()` compares `String(previousKey) !== String(groupKey)`
and calls `removeGroupPropertiesForFlags(groupType)` before `groups({ [groupType]: groupKey })`
([PostHog/posthog-js#6146](https://github.com/PostHog/posthog-js/pull/6146)).
`packages/browser/src/posthog-core.ts:3889-3892` calls `resetGroupPropertiesForFlags(groupType)`
whenever `existingGroups[groupType] !== groupKey`, which also fires on the first call for a type.
posthog-ios `PostHog/PostHogSDK.swift` `group(type:key:groupProperties:options:)` only merges
through `setGroupPropertiesForFlagsIfNeeded` and never removes, so posthog-ios, posthog-android and
the SDKs that wrap them still carry the previous group's properties into the reload.

Covering tests: posthog-js `packages/core/src/__tests__/posthog.groups.spec.ts` covers a replaced
key, `42` followed by `'42'`, and `$groups` on `capture()` and `identify()`.

#### Scenario: Replacing a group key drops that group type's cached flag properties (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** group is called with type "company", key "company-a", and properties:
  | property | value      |
  | plan     | enterprise |
- **WHEN** group is called with type "company" and key "company-b"
- **AND** reload feature flags is called
- **THEN** the feature flag request should include group "company" with key "company-b"
- **AND** the feature flag request should not include a group property "plan" for group type "company"

#### Scenario: Another group type keeps its cached flag properties (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** group is called with type "project", key "project-1", and properties:
  | property | value |
  | tier     | gold  |
- **AND** group is called with type "company", key "company-a", and properties:
  | property | value      |
  | plan     | enterprise |
- **WHEN** group is called with type "company" and key "company-b"
- **AND** reload feature flags is called
- **THEN** the feature flag request should include group property "tier" with value "gold" for group type "project"
- **AND** the feature flag request should not include a group property "plan" for group type "company"

#### Scenario: A numerically equal group key keeps the cached flag properties (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** group is called with type "company", key 42, and properties:
  | property | value      |
  | plan     | enterprise |
- **WHEN** group is called with type "company" and key "42"
- **AND** reload feature flags is called
- **THEN** the feature flag request should include group property "plan" with value "enterprise" for group type "company"

#### Scenario: The first group call for a type keeps properties set before it (@client)
- **GIVEN** a fresh SDK acceptance test harness
- **AND** the SDK clock is fixed at "2025-01-01T00:00:00Z"
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **GIVEN** the SDK is initialized with token "test-token"
- **AND** set group properties for flags is called for group type "company" with properties:
  | property | value      |
  | plan     | enterprise |
- **WHEN** group is called with type "company" and key "company-a"
- **AND** reload feature flags is called
- **THEN** the feature flag request should include group property "plan" with value "enterprise" for group type "company"
