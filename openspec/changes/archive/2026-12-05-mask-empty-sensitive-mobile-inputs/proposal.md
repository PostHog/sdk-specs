## Why

`session-replay-privacy` says sensitive inputs are masked by default and that password and secure
controls stay masked whatever the resolved flags say, but it never says whether an input that is
**empty** when masks are measured gets a mask rectangle. That gap had a real consequence: iOS masked
a sensitive `UITextField` only when it already held text or a placeholder, so when autofill filled an
empty login field between the main-thread mask measurement and the frame rendering, the email — and
in one reported recording the password — was recorded unmasked.

Android never applied a text-presence check to a sensitive input, so the two platforms disagreed on
a privacy outcome that the spec left open.

## What Changes

- `session-replay-privacy`: an editable mobile text input that is sensitive SHALL be masked while it
  is empty; the mask rectangle follows the input's sensitivity, not its current content. A masked
  input is still walked for subviews. A non-editable text view that is sensitive only through a
  category flag or a mask marker MAY keep a text-presence check; one that is secure or has a
  sensitive content type SHALL be masked while empty.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-privacy`: **A sensitive mobile text input is masked while it is empty** (added)

## Impact

- Source: posthog-ios [#1153](https://github.com/PostHog/posthog-ios/pull/1153) (merged 2026-12-04)
  drops the text/placeholder check for sensitive text fields, masks empty secure or
  sensitive-content-type text views, and walks a masked field's subviews. The PR states the change
  matches Android's `isTextInputSensitive`, which has no text-presence check.
- Visible behavior: with all-text-inputs masking on (the default), an empty field with no placeholder
  now renders as a masked block.
- Wrapper SDKs that delegate capture to posthog-ios or posthog-android inherit this. posthog-unity,
  which captures its own frames, is unaudited here.
