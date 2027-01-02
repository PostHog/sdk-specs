## Why

`session-replay-privacy` says that elements tagged with a blocking marker such as `ph-no-capture`
are redacted, but it says nothing about the records the browser recorder writes for an element it
did not observe directly. Picking a radio button makes the recorder write an unchecked input record
for every other radio button in the same named group, and that companion record carried the
element's `value` even when the blocking rules covered it. A site that blocks one option of a
radio group therefore still published that option's value in replay as soon as a visitor picked a
different option in the same group.

posthog-js closed that hole in
[posthog-js#6372](https://github.com/PostHog/posthog-js/pull/6372). The spec is the text a site
reads when it decides which marker protects a field, so it needs to state the guarantee rather than
leave it to the recorder's implementation.

## What Changes

- `session-replay-privacy`: new requirement **Browser replay skips blocked radio buttons in group
  updates** — the blocking rules cover companion records as well as directly observed elements, the
  recorder forgets a blocked companion's remembered value so a later pick records once nothing
  blocks it any more, and unblocked companions still record as unchecked.

No existing requirement changes, and no wire format changes.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-privacy`: one added requirement covering browser radio-group companion records.

## Impact

Not a breaking change for the contract: the new requirement removes data from replay rather than
adding any. Sites that block one option of a radio group see that option's value disappear from
replay, which is the intended outcome.

Browser only. Mobile recorders capture screenshots and have no equivalent companion-record path, so
nothing in this change applies to them.
