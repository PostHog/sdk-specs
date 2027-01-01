## ADDED Requirements

### Requirement: Browser replay keeps ignored and credential input values out of snapshots

Browser replay SHALL keep the value of an ignored input and of a credential input out of every
recorded payload — the full snapshot, serialized added nodes, and attribute mutations — not only out
of input events. Marking a field is otherwise ineffective: a page snapshot carries the field's
current value, so a value that only the input observer skips is still recorded.

**Ignored inputs.** An `<input>` or `<textarea>` that matches `ignoreClass` (`ph-ignore-input` in
posthog-js, matched against the element's own class list, as a class name or, when a regular
expression is supplied, as a pattern) or matches `ignoreSelector` SHALL be recorded with its value
replaced by exactly eight asterisks (`********`), whatever the value's length, and with an empty
value when the field holds no value. `maskInputFn` SHALL NOT be consulted for an ignored input,
because a custom function may return the value unchanged and because a length-preserving mask would
leak the value's length. The replacement SHALL also cover the label of an ignored
`<input type="submit">` or `<input type="button">`, which is carried in the same `value` attribute.

The ignore controls mask a typed value, not a choice: they SHALL NOT apply to `<select>`, and the
selected option, the checked state of a radio button, and the checked state of a checkbox SHALL
still be recorded for an ignored element. A site that must keep a choice out of the recording uses
the block controls (`ph-no-capture` / `blockSelector`) instead. Only the `value` attribute is
masked; a copy of the value in another attribute (for example `aria-valuenow`) SHALL still be
recorded unless the block controls or `maskAttributeFn` remove it.

**Credential inputs.** The `maskInputOptions.password` option — which posthog-js turns on by
default, including when the caller supplies a partial `maskInputOptions` — SHALL additionally cover
any `<input>` or `<textarea>` whose `autocomplete` attribute contains the token `current-password`,
`new-password`, or `one-time-code`. Tokens are compared case-insensitively against the attribute's
whitespace-separated tokens, so other tokens alongside them (such as `section-login` or `webauthn`)
SHALL NOT prevent the match. The rule reads the attribute's current value and applies wherever
`maskInputOptions` applies: snapshots, mutations, and input events. A caller that sets
`password: false` turns the rule off; the field's own `type` or tag name can still mask it through
its own `maskInputOptions` entry. The rule SHALL NOT apply to `<select>`, because a snapshot marks
the chosen option and masking only the value would not hide the choice. A credential input masked
by this rule is masked like any other covered input: `maskInputFn` decides the recorded text when
one is supplied, and otherwise the value becomes one asterisk per character.

**Cleared masked fields.** When a masked field — ignored, covered by `maskInputOptions`, or covered
by `maskAllInputs` — holds no value at serialization time but carries a `value` attribute or child
text, the snapshot SHALL record an empty value rather than falling back to that default, so clearing
a prefilled masked field does not publish the default in plain text. `maskInputFn` SHALL NOT be
called when there is no text to mask.

**Invalid privacy selectors.** When `ignoreSelector`, `blockSelector`, or `maskTextSelector` is not
a valid selector in the current browser, the recorder SHALL log an error and SHALL NOT start
recording, rather than record a page whose privacy controls silently match nothing. A browser
rejects a whole selector list when any part of it is invalid or unsupported, so a single
unsupported part would otherwise unmask every element the list names.

Reference: posthog-js `origin/main` `959f536`, `packages/rrweb/rrweb-snapshot/src/utils.ts:915-975`
(credential autocomplete and the ignored-input replacement),
`packages/rrweb/rrweb-snapshot/src/snapshot.ts:396-406` (the ignore check) and `:1114-1140`
(snapshot value selection, including the cleared-field case),
`packages/rrweb/rrweb/src/record/index.ts:421-440` (invalid selector check),
`packages/rrweb/rrweb/src/record/mutation.ts:809` and `:904-906` (attribute mutations),
`packages/rrweb/rrweb/src/record/observer.ts:552-572` (input events),
`packages/browser-next/src/products/session-recording/recorder.ts:468-474` (`ph-ignore-input` and
the forced `password: true`). Tests:
`packages/rrweb/rrweb/test/record/ignored-input-masking.test.ts` and
`packages/browser/playwright/mocked/session-recording/session-recording-masking.spec.ts`
("never emits the value of ignored or credential inputs when inputs are unmasked"). Shipped in
PostHog/posthog-js#6358, #6368 and #6369.

#### Scenario: An ignored input's value stays out of the snapshot when inputs are unmasked
- **GIVEN** browser replay runs with `maskAllInputs` `false`
- **AND** an `<input class="ph-ignore-input">` holds the value "SECRET_VALUE"
- **WHEN** a full snapshot, an added-node mutation, or an attribute mutation records that input
- **THEN** the recorded `value` is `********`
- **AND** no recorded payload contains "SECRET_VALUE"

#### Scenario: An ignored input's mask hides the value's length
- **GIVEN** browser replay runs with a `maskInputFn` that returns its input unchanged
- **AND** an `<input class="ph-ignore-input">` holds a 30-character value
- **WHEN** a full snapshot records that input
- **THEN** the recorded `value` is `********`
- **AND** `maskInputFn` is not called for that input

#### Scenario: An ignored element's choice is still recorded
- **GIVEN** browser replay runs with `maskAllInputs` `false`
- **AND** a `<select class="ph-ignore-input">` has an option with value "chosen-option" selected
- **WHEN** a full snapshot records that element
- **THEN** the recorded `value` is "chosen-option"

#### Scenario: The password option masks a one-time code field
- **GIVEN** browser replay runs with `maskAllInputs` `false` and no `maskInputOptions` override
- **AND** an `<input autocomplete="section-login One-Time-Code" type="text">` holds the value "123456"
- **WHEN** a full snapshot, a mutation, or an input event records that input
- **THEN** no recorded payload contains "123456"

#### Scenario: Turning the password option off records a one-time code field
- **GIVEN** browser replay runs with `maskAllInputs` `false` and `maskInputOptions` `{ password: false }`
- **AND** an `<input autocomplete="one-time-code">` holds the value "123456"
- **WHEN** a full snapshot records that input
- **THEN** the recorded `value` is "123456"

#### Scenario: A cleared masked field records as empty
- **GIVEN** browser replay runs with `maskAllInputs` `true`
- **AND** an `<input value="prefilled@example.com">` whose value the person has cleared
- **WHEN** a full snapshot records that input
- **THEN** the recorded `value` is empty
- **AND** no recorded payload contains "prefilled@example.com"

#### Scenario: An invalid privacy selector stops recording
- **GIVEN** `ignoreSelector`, `blockSelector`, or `maskTextSelector` is not a valid selector in the current browser
- **WHEN** the recorder starts
- **THEN** the recorder logs an error naming the option and the selector
- **AND** no replay payload is recorded

## Narrative alignment

When syncing this delta, update the **Public signature(s)** markup-control comment for
`class="ph-ignore-input"` from "ignore input changes" to "mask input value, ignore input changes",
because the class now also replaces the value in snapshots and attribute mutations.
