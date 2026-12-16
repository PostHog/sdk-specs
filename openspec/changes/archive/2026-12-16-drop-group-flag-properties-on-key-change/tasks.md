## 1. Spec delta

- [x] 1.1 Add one requirement to `group`, **Replacing a group's key drops that group type's cached flag properties**
- [x] 1.2 State the per-type scope, the write-after-removal ordering, the canonical string key comparison, and the first-call carve-out with the posthog-js browser divergence
- [x] 1.3 State that the removal belongs to the public `group(...)` entry point, not an internal `$groups` merge helper
- [x] 1.4 Add the replaced-key, other-type, numeric-key and first-call scenarios
- [x] 1.5 Sync the delta into `openspec/specs/group/spec.md`

## 2. Hand edits outside requirement blocks

- [x] 2.1 `group/spec.md` Behavior step 6: say the cache is dropped for that group type when its key is replaced, before the flag reload
- [x] 2.2 `group/spec.md` Lifecycle behavior: extend the "Re-calling `group(...)` with a different `groupKey` overwrites the previous mapping" line with the cache removal
- [x] 2.3 `set-group-properties-for-flags/spec.md` Lifecycle behavior and Interactions: say `group(...)` also drops a group type's overrides when it replaces that type's key
- [x] 2.4 Grep `openspec/specs/` for other mentions of the group-properties-for-flags cache

## 3. Acceptance features

- [x] 3.1 `acceptance/public/group.feature`: add the replaced-key, other-type, numeric-key and first-call scenarios
- [x] 3.2 Keep the descriptive `@client` tag; do not add `@sdk:client` until an adapter runs them end to end

## 4. Compliance notes (finish step; not edited in this change)

- [x] 4.1 Record which SDKs do not conform yet — posthog-ios, posthog-android and the SDKs wrapping them never drop the cache, posthog-js browser also clears on the first call — in the proposal's reference mapping. Per-SDK scores in `compliance/` are re-scored when the SDK changes ship, not here

## 5. Validation and archive

- [x] 5.1 Run `openspec validate drop-group-flag-properties-on-key-change --strict --no-interactive`
- [x] 5.2 Run `openspec validate --specs --strict --no-interactive` after the sync
- [x] 5.3 Archive the change under `openspec/changes/archive/`
