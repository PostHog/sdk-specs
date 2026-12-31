## Why

`session-replay-privacy` describes `ph-ignore-input` only as "ignore input changes" and describes
`maskInputOptions.password` only as an input-type switch. posthog-js now guarantees more than that
on the browser, and the spec is the part sites read when they decide which marker protects a field.

- A `ph-ignore-input` field used to have its value recorded in page snapshots whenever
  `maskAllInputs` was off, because the class only suppressed input events.
  [PostHog/posthog-js#6358](https://github.com/PostHog/posthog-js/pull/6358) masks the value in
  snapshots and attribute mutations too, as a fixed eight asterisks and without consulting
  `maskInputFn`, and applies the same rule to `ignoreSelector`.
- A site that records inputs but masks passwords still recorded one-time codes, and a password
  field shown as text, in plain text.
  [PostHog/posthog-js#6368](https://github.com/PostHog/posthog-js/pull/6368) extends the `password`
  option to the `current-password`, `new-password` and `one-time-code` `autocomplete` tokens.
- Clearing a prefilled masked field published the field's default value in the next snapshot, even
  under the default `maskAllInputs`.
  [PostHog/posthog-js#6369](https://github.com/PostHog/posthog-js/pull/6369) records a cleared
  masked field as empty.

The three shipped as one stack. None of this is in the spec, and the first two change which fields
stay out of a recording, so sites cannot infer the floor from the current text.

## What Changes

- `session-replay-privacy`: new requirement **Browser replay keeps ignored and credential input
  values out of snapshots**, covering the ignored-input replacement and its limits (value only,
  not a choice, not `<select>`), the credential `autocomplete` tokens the `password` option covers,
  the cleared-masked-field rule, and the fail-closed behavior for an invalid `ignoreSelector`,
  `blockSelector` or `maskTextSelector`. Seven scenarios.
- `session-replay-privacy`: the **Public signature(s)** comment for `class="ph-ignore-input"` now
  says the class masks the value as well as ignoring input changes.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-privacy`: one added browser requirement and one comment line.

## Impact

Browser-only. Recordings change for sites that set `maskAllInputs: false` and use
`ph-ignore-input`, `ignoreSelector`, or credential `autocomplete` hints, and for any site where a
person clears a prefilled masked field: those values are now masked or empty. No mobile SDK is in
scope — the mobile masking floor is its own requirement. No wire format or configuration option
changes.
