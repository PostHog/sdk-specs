## Overview

`fontFamily` is one appearance field with several shipped behaviors. posthog-ios and the
posthog-android Compose renderer now agree on how a non-CSS renderer reads it, so the requirement
writes their shared reading down: take the first family of the CSS list, treat `inherit` and
`system-ui` as keywords rather than families, apply the result everywhere in the survey, and fall
back safely. The requirement was then audited against posthog-js, posthog-react-native,
posthog-flutter, posthog-ios, and posthog-android, and tightened where they differ.

## Key Decisions

- **The value is a CSS list.** The Surveys API accepts any string, and programmatic configs can send
  a CSS list such as `"Times New Roman", serif`. The survey editor offers only single-family values,
  so lists arrive through the API or programmatic configs. iOS (`surveyFontFamilyName` in
  `PostHog/Surveys/Utils/SurveyFontFamily.swift`) and Android (`surveyFontFamilyName` in
  `posthog-android-surveys-compose/.../theme/SurveyAppearance.kt`) both use only the first family,
  unquoted and trimmed. A native font loader asked for the whole string finds nothing.
- **A quoted first family keeps its commas.** CSS allows a comma inside a quoted family name, and iOS
  keeps it (`"Georgia, Display"` in `SurveyFontFamilyTests`). Android splits on the first comma
  before it removes quotes, so it reads that rare value differently.
- **Keep the original casing, match case-insensitively only where the platform allows.** CSS family
  names are case-insensitive, but bundled-font loaders such as React Native Android's and Flutter's
  are case-sensitive, so lowercasing a name would break an app-bundled font. The requirement passes
  the original casing to such a loader. iOS compares the resolved `familyName` case-insensitively.
  Android's system font aliases match by lowercase name, so an SDK MAY lowercase a name only to match
  a known alias. React Native Android does this for eight web-font names and leaves other names as
  written, and the Android Compose renderer lowercases everything because it only resolves device
  fonts.
- **`inherit` and `system-ui` are keywords, not families.** `inherit` is the survey editor's default
  and a CSS keyword, and `system-ui` is a CSS generic family. A native font loader asked for either
  gets nothing, so a non-CSS renderer never passes them on. iOS and Android check the keywords
  against the first family, so `inherit, serif` reads as `inherit`. An empty first family (`, serif`)
  is unset, and does not fall through to the next entry.
- **`inherit` means the host font and `system-ui` means the system font.** This mirrors CSS and
  posthog-react-native. There `inherit` (or an absent or empty value) uses the font the host app
  configured for surveys, and falls back to the OS system font when none is set, while `system-ui`
  goes straight to the OS system font and skips the host setting. SDKs with no such host setting,
  such as iOS and Android, render `inherit` in the default survey font, which is already the system
  font, so both keywords look the same there.
- **A CSS renderer keeps CSS semantics.** posthog-js emits `inherit` verbatim, so the survey takes
  the host document's font, and applies that default to an absent field. An explicit null or empty
  value takes the js default stack instead. Both are the js renderer's default font, so the
  requirement allows them rather than forcing one. It also stops a CSS renderer from appending its
  default stack after `inherit`, since a CSS-wide keyword cannot be part of a list.
- **Apply at the root of the survey surface, not per widget.** posthog-flutter#654 moved the font
  from individual `TextStyle`s to the sheet root because per-widget application missed button labels
  and text-field placeholders. iOS applies it through a `surveyFont` modifier that keeps each text
  style's size and Dynamic Type scaling, and Android registers the weights the sheet uses so button
  labels keep their Medium face. The requirement states the surfaces and the preserved attributes,
  not the mechanism.
- **An unresolvable family is a silent fallback.** iOS builds a family descriptor and keeps the
  system font when the resolved family does not match, Android's `DeviceFontFamilyName` falls back to
  the default typeface, Flutter falls back in the framework, and a browser walks the rest of the
  stack. None of them fail the survey.
- **Delegating SDKs pass the raw value through.** The iOS and Android display models carry
  `fontFamily` unchanged to a host or wrapper renderer, which is how posthog-flutter receives it.
  Normalizing in the pass-through layer would hide the sentinel from a renderer that handles CSS
  correctly.

## Alternatives Considered

- **Normalize `inherit` to null in the pass-through display model.** Rejected: a CSS-based wrapper
  renderer can use `inherit` as written, and dropping it loses the distinction between "the survey
  author chose the default" and "the field was absent".
- **Try each family in the CSS list until one resolves.** Rejected: neither native SDK does it, and
  the trailing entries are usually CSS generic families (`serif`, `sans-serif`) with no native
  equivalent.
- **Specify a concrete default font stack.** Rejected: the default is per-platform by design, and
  posthog-js's stack is a browser concern. The requirement anchors on "the SDK's existing default"
  so applying the field cannot regress a survey that does not set one.

## Known SDK Gaps

These are SDK follow-ups, not spec changes.

- **posthog-flutter** trims the value and treats empty and `inherit` as unset, but then passes the
  whole string to `TextStyle(fontFamily:)`. It does not parse a CSS list, matches case-sensitively,
  and sends `system-ui` to the font loader as a family name, so it falls back to the app font
  instead of the system font.
- **posthog-android** splits on the first comma before it strips quotes, so a quoted name that
  contains a comma reads differently from iOS.

## Open Questions

None.
