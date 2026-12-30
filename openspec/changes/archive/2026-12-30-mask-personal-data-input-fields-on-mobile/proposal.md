## Why

`session-replay-privacy` states the mobile masking floor only as "Password/secure text fields
remain masked even when broad text masking is disabled" (Behavior item 7). The shipped mobile SDKs
guarantee more than that, and now all three agree on it:

- posthog-ios has long masked any field whose `UITextContentType` is in `sensibleTypes` — one-time
  code, credit card number, telephone, email, username, URL, name parts, location and address parts
  — in addition to `isSecureTextEntry`.
- posthog-flutter does the same through `isSensitiveTextInput`, using `obscureText`, a sensitive
  `keyboardType` list and a large sensitive `autofillHints` set.
- posthog-android masked only password fields when `maskAllTextInputs` was off.
  [posthog-android#1102](https://github.com/PostHog/posthog-android/pull/1102) (merged 2026-12-29)
  closed that gap, adding email, phone, person-name, postal-address and URI input types and a list
  of sensitive `autofillHints`, so the same app no longer records those fields in clear text only on
  Android.

The spec is behind the implementations: it understates the guaranteed floor, which is the part
users rely on for privacy.

## What Changes

`openspec/specs/session-replay-privacy/spec.md`:

- Adds the requirement **Mobile replay masks fields tagged as secret or personal data**, naming the
  categories a mobile SDK SHALL mask when the resolved all-text flag is `false`, the exact-match
  rule for tags (with the payment-card and SMS one-time-code prefix families as the exception),
  masking of empty sensitive fields, and the precedence of an explicit unmask marker.
- Behavior item 7 and the matching precedence line under **Concurrency & ordering guarantees** point
  at the new requirement instead of describing the floor as password fields only.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `session-replay-privacy`: new requirement **Mobile replay masks fields tagged as secret or
  personal data**.

## Impact

- Specs only. No SDK code changes in this repository and no public API change in any SDK.
- posthog-ios, posthog-android (from `4.7.x`) and posthog-flutter already satisfy the SHALL list.
  posthog-react-native and posthog-kmp inherit it from the native SDK they delegate capture to.
- Two named follow-ups are recorded rather than specced away: Jetpack Compose on posthog-android
  exposes only `SemanticsProperties.Password` to the SDK, so Compose fields in the other categories
  are not detected; posthog-unity captures its own frames and does not implement the rule yet.
- Birth date and gender are a SHOULD, not a SHALL: posthog-android and posthog-flutter mask them,
  posthog-ios has no content type for either in its sensitive list today.
