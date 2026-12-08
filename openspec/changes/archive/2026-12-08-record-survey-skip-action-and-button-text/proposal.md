## Why

Every SDK with built-in survey UI has now added an explicit **Skip** action for optional questions,
and all of them did it the same way:
[posthog-js#5995](https://github.com/PostHog/posthog-js/pull/5995) (browser and React Native),
[posthog-ios#1146](https://github.com/PostHog/posthog-ios/pull/1146),
[posthog-android#1030](https://github.com/PostHog/posthog-android/pull/1030), and
[posthog-flutter#758](https://github.com/PostHog/posthog-flutter/pull/758). With the iOS and Android
ports now merged, the behavior is shipped across the whole client-SDK surface.

The recently archived **Skipped optional survey questions record no answer** requirement defines what
a skip *records*, but says nothing about the renderer surface that produces it. Before this work an
optional question kept Submit enabled, and pressing Submit with nothing entered quietly counted as a
skip; an optional question that auto-submits (`skipSubmitButton`) could not be skipped at all. Every
built-in renderer has now converged on the same contract:

- a separate, low-emphasis Skip control on optional open text, rating, single choice and multiple
  choice questions, shown whether or not the question is answered, and on optional auto-submit
  questions on its own;
- Submit disabled until the question has an answer (the same "answered" test the record-no-answer
  requirement already defines), keeping the survey's own button text rather than being relabeled;
- a new `appearance.skipButtonText` field for the Skip control's label, defaulting to "Skip" when
  blank or missing, translatable via `translations[lang].skipButtonText`, and carried through the
  display model for host and wrapper renderers (exposed on `PostHogDisplaySurveyAppearance` for
  posthog-flutter).

`skipButtonText` is a new contractual appearance field name — like the existing
`introScreenButtonText` — and the Skip surface is a shared renderer contract. The `surveys` spec
documents neither, so this records both.

## What Changes

- Add the **Optional survey questions offer a Skip action** requirement to the `surveys` capability.
- SDKs that render built-in survey UI show a Skip control on optional open text, rating, single
  choice and multiple choice questions, including optional questions that auto-submit.
- Submit stays disabled until the question is answered (reusing the existing "answered" definition),
  and keeps the survey's own button text.
- Required and link questions get no Skip control.
- Add the `appearance.skipButtonText` field: the Skip control's label, defaulting to "Skip" when
  blank or missing, translatable per language, and carried unchanged through a display model built
  for a host, wrapper, or framework-native renderer.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `surveys`: adds the **Optional survey questions offer a Skip action** requirement and the
  `appearance.skipButtonText` field.

## Impact

No wire-format change: what a skip records is already governed by the **Skipped optional survey
questions record no answer** requirement, and this change only records the renderer surface and the
new appearance field that drive it. The `skipButtonText` field is additive — a survey that sets none
renders the default "Skip" label. SDKs that build a display model for a host renderer (Flutter and
other wrappers) carry the resolved label through `PostHogDisplaySurveyAppearance` so the host shows
the same control.
