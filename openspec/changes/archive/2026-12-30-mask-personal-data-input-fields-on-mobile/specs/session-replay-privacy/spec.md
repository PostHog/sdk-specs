## ADDED Requirements

### Requirement: Mobile replay masks fields tagged as secret or personal data

A mobile SDK that captures session replay SHALL mask the text of an input whose platform metadata
marks it as holding a secret or personal data, even when broad text-input masking is off — that is,
when the resolved all-text flag (`maskAllTextInputs` on posthog-ios, posthog-android and
posthog-flutter, combined with remote `masking.mobile.maskAllText` under "The stricter side wins,
per flag") is `false`. This is the masking floor that Behavior item 7 names; it is wider than
password fields alone.

The SDK SHALL mask a field that the platform marks as any of:

- **Secret entry** — a secure, obscured or password entry mode, or a password, new-password or
  Wi-Fi-password tag.
- **One-time code** — including a per-digit SMS code field.
- **Payment card details** — number, security code, expiry and cardholder name.
- **Credential identifier** — username, new username, or a generic credential tag.
- **Email address.**
- **Telephone number** — including a country code, area code or other part of one.
- **Person name** — including a prefix, given, middle, family or suffix part, and a nickname.
- **Postal address or location** — including a street, locality, region, country or postal-code
  part.
- **URL or URI.**

The SDK SHOULD also mask a **birth date** or **gender** field where the platform exposes such a
tag. posthog-android and posthog-flutter do; posthog-ios has no content type for either in its
sensitive list today, so this is a SHOULD rather than a SHALL.

The SDK MAY mask further categories its platform exposes, such as posthog-ios's organization name
or posthog-flutter's job title, language, photo and transaction tags.

A field tag the SDK does not recognise SHALL NOT mask by itself, and the SDK SHALL match tags
exactly rather than by substring, so a tag such as `notApplicable` or `promoCode` leaves the field
unmasked. The payment-card and SMS one-time-code families are the exception: their per-field tags
(`creditCardNumber`, `creditCardExpirationMonth`, `smsOTPCode3`, …) SHALL be matched by their
family prefix. Tag comparison SHALL ignore case.

The SDK SHALL mask such a field whether or not it currently holds text, because autofill can fill
it after the SDK has measured the frame's mask rectangles. This differs from the broad all-text
rule, which an SDK MAY apply only to a field that holds text or a hint.

An explicit unmask marker (`ph-no-mask` or its platform equivalent) SHALL keep its precedence over
this rule, as "An unmask marker keeps its precedence" states for category masking. A resolved
remote flag of `false` SHALL NOT unmask these fields, per "Always-mask rules are unchanged by
remote masking".

Reference: posthog-ios `PostHog/Replay/UITextInputTraits+Util.swift` (`isSecureTextEntry` plus
`sensibleTypes`), posthog-flutter
`posthog_flutter/lib/src/replay/mask/sensitive_text_input.dart` (`obscureText`, the sensitive
`keyboardType` list and `_sensitiveAutofillHints`), and posthog-android
`posthog-android/src/main/java/com/posthog/android/replay/PostHogReplayIntegration.kt`
(`sensitiveTextVariations`, `sensitiveAutofillHints` and `sensitiveAutofillHintPrefixes`), which
converged on this floor in posthog-android#1102. Where a platform exposes both an input type and an
autofill tag, either one marking the field is enough.

Known divergences: on posthog-android, Jetpack Compose text fields expose only
`SemanticsProperties.Password` to the SDK, so a Compose field in the other categories is not
detected; closing that gap is a named follow-up. posthog-react-native and posthog-kmp inherit this
behavior from the native SDK they delegate capture to. posthog-unity captures its own frames and
does not implement this requirement yet; its conformance is a named follow-up.

#### Scenario: A personal-data field is masked with text masking off
- **GIVEN** mobile session replay is active with the resolved all-text flag `false`
- **AND** a screen holds an email field, a telephone field, a person-name field, a postal-address
  field and a URL field, each containing text
- **WHEN** a replay frame is captured
- **THEN** each of those fields is masked

#### Scenario: A card, one-time-code or credential tag masks a field whose input type says nothing
- **GIVEN** mobile session replay is active with the resolved all-text flag `false`
- **AND** a plain numeric field is tagged as a payment-card number, another as the third digit of an
  SMS one-time code, and another as a username
- **WHEN** a replay frame is captured
- **THEN** each of those fields is masked

#### Scenario: An empty sensitive field is still masked
- **GIVEN** mobile session replay is active with the resolved all-text flag `false`
- **AND** a telephone field and a payment-card-tagged field are both empty
- **AND** a plain text field is also empty
- **WHEN** a replay frame is captured
- **THEN** the telephone field and the payment-card-tagged field are masked
- **AND** the plain text field is not masked

#### Scenario: An unrecognised tag does not mask
- **GIVEN** mobile session replay is active with the resolved all-text flag `false`
- **AND** a plain text field is tagged `promoCode` and another is tagged `notApplicable`
- **WHEN** a replay frame is captured
- **THEN** neither field is masked

#### Scenario: An unmask marker wins over the sensitive-field rule
- **GIVEN** mobile session replay is active with the resolved all-text flag `false`
- **AND** a telephone field carries an explicit unmask marker
- **WHEN** a replay frame is captured
- **THEN** that field is not masked
