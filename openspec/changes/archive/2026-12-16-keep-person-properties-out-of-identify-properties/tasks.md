## 1. Spec delta

- [x] 1.1 Add one requirement to `identify`, **Server identify sends person properties only in `$set`**
- [x] 1.2 State what the event's `properties` do carry, the merge rule for a `$set` supplied through an event-property argument, and the observable insight-filtering consequence
- [x] 1.3 Add the no-copy scenario and the separate-event-properties scenario
- [x] 1.4 Sync the delta into `openspec/specs/identify/spec.md`

## 2. Hand edits outside requirement blocks

- [x] 2.1 `identify/spec.md` server flow, Behavior step 2: say the event's `properties` carry event metadata only, not a copy of the person properties
- [x] 2.2 Grep `openspec/specs/` for other places that describe the `$identify` payload shape

## 3. Acceptance features

- [x] 3.1 `acceptance/public/identify.feature`: add the two scenarios
- [x] 3.2 Keep the descriptive `@server` tag; do not add `@sdk:server` until an adapter runs them end to end

## 4. Compliance notes (finish step; not edited in this change)

- [x] 4.1 posthog-php still copies person properties into the event `properties` and does not conform; recorded in the proposal's reference mapping. Per-SDK scores in `compliance/` are re-scored when the SDK change ships, not here

## 5. Validation and archive

- [x] 5.1 Run `openspec validate keep-person-properties-out-of-identify-properties`
- [x] 5.2 Run `openspec validate identify --type spec` after the sync
- [x] 5.3 Archive the change under `openspec/changes/archive/`
