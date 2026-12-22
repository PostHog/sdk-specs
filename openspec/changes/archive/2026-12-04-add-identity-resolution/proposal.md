## Why

The `identify`, `alias`, `reset` and `bootstrap` specs say which event an SDK call sends.
Every one of their scenarios stops at the wire event.
No spec says what PostHog does with that event: which person keeps which distinct ID, when two persons merge, and when a merge is refused.

Without that, an SDK spec can be correct on the wire and still describe a call that does not do what its name says.
Two examples in this repo today:

- `acceptance/public/alias.feature` specs server `alias` as `distinct_id: anon-123, alias: user-123`.
  Ingestion keeps the `distinct_id` side, so this merges the user into the anonymous person, and it is refused when the user's person is already restricted.
- The `identify` scenario "Server identify without explicit or contextual identity generates a personless UUID" sends an `$identify` event with person processing off.
  Ingestion drops that event.

The ingestion contract has to be written down before those specs can be judged against it.

## What Changes

- **New capability `identity-resolution`**: the ingestion contract for person identity, as scenarios with wire events in and persons and distinct IDs out.
  It records what ingestion does today. It changes no SDK and no ingestion code.
- Eight requirements: person creation, the three events that link distinct IDs, the link outcome for each state, merge property rules, the merge restriction (`is_identified`), blocked distinct IDs, link events with person processing off, and the merge size limit.
- **`acceptance/private/identity-resolution.examples.json`**: the same scenarios as data.
  Each case is a list of wire events and the persons that must exist afterwards.
  A test in `PostHog/posthog` can replay the file through real ingestion, so the spec cannot drift from the code without a failing test.
  Eight cases replay the event stream of an existing SDK acceptance scenario, so the outcome of what those scenarios prescribe is tested.
- A row in the capability table in `README.md`.

## Capabilities

### New Capabilities

- `identity-resolution`: what ingestion does with the events that create persons and link distinct IDs.

### Modified Capabilities

None.
`identify`, `alias`, `reset`, `bootstrap`, `capture` and `create-person-profile` are referenced, not changed.

## Impact

Specifications and one data file only.
No SDK changes and no ingestion changes.

The SDK test harness cannot run this spec, because no SDK implements it.
The examples file is how it is checked: by a contract test in `PostHog/posthog`, in a follow-up there.

Follow-ups, each a separate change:

- `alias`: decide the direction of server `alias`. Proposed: `distinct_id` is the user ID and `alias` is the anonymous ID.
- `identify`: decide what a second client `identify` with a different ID and no `reset` does. Proposed: switch IDs, send no link, log a warning.
- `identify`: decide whether server `identify` takes an optional anonymous ID. Proposed: yes.
- `identify`: the personless server `$identify` is dropped by ingestion. Decide what the SDK should send instead.
- Journey scenarios across several SDK surfaces, checked by replaying the events an SDK sends against this contract.
- Ingestion: a first-class way to restrict a distinct ID that never was the target of a link.
