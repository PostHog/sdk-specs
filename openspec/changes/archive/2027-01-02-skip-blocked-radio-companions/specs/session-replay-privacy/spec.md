## ADDED Requirements

### Requirement: Browser replay skips blocked radio buttons in group updates

The blocking rules SHALL cover every input record the browser recorder writes, not only the records
for an element it observed directly.

When a radio button becomes checked, the recorder writes an unchecked input record for every other
radio button of the same `name` in the same document, carrying that element's `value`. For such a
companion the recorder SHALL write no record when `blockClass` (default `ph-no-capture`) or
`blockSelector` matches the companion itself or any of its ancestors, under the same matching rules
that apply to a directly observed element. A companion that nothing blocks SHALL still record as
unchecked.

Skipping the record SHALL also discard the companion's remembered last input value, so that a later
pick of that radio button, once nothing blocks it any more, records as checked instead of being
dropped as a repeat of a value the recorder never sent.

A radio button whose ancestor was already blocked before recording started was never at risk,
because the recorder assigns it no node ID.

This requirement is browser-only. Mobile recorders capture screenshots and write no companion input
records.

Reference: posthog-js [#6372](https://github.com/PostHog/posthog-js/pull/6372), merge commit
`30f4225a8`, `packages/rrweb/rrweb/src/record/observer.ts` (the radio-group companion loop at the
end of `processInput`; the directly observed target was already skipped by the `isBlocked` guard at
the top of the same function). Tests:
`packages/rrweb/rrweb/test/record/blocked-radio-group.test.ts`.

#### Scenario: A radio button blocked by the block class is left out of the group update
- **GIVEN** a radio group whose first option carries the block class and whose second option is checked
- **AND** session replay is recording
- **WHEN** the visitor picks a third option in the same group
- **THEN** the recorded events carry no input record for the blocked option
- **AND** the recorded events carry no occurrence of the blocked option's value

#### Scenario: `blockSelector` leaves a radio button out of the group update
- **GIVEN** a radio group whose first option matches `blockSelector` and whose second option is checked
- **AND** session replay is recording
- **WHEN** the visitor picks a third option in the same group
- **THEN** the recorded events carry no input record for the option that matches `blockSelector`

#### Scenario: Companions that nothing blocks still record as unchecked
- **GIVEN** a radio group whose first option is blocked and whose second option is checked
- **AND** session replay is recording
- **WHEN** the visitor picks a third option in the same group
- **THEN** the second option records an input with its value and `isChecked` `false`

#### Scenario: A radio button records again once its ancestor stops being blocked
- **GIVEN** a radio group whose first option is checked and inside a parent element
- **AND** session replay is recording
- **WHEN** the parent element gains the block class
- **AND** the visitor picks a second option in the same group
- **THEN** the recorded events carry no input record for the first option
- **WHEN** the parent element loses the block class
- **AND** the visitor picks the first option again
- **THEN** the first option records an input with its value and `isChecked` `true`
