## Overview

The **Skipped optional survey questions record no answer** requirement already settled what a skip
records. This change records the renderer surface that produces a skip, now that every built-in
survey UI has converged on it. The winner is the shared behavior in posthog-js#5995,
posthog-ios#1146, posthog-android#1030 and posthog-flutter#758: a separate Skip control on optional
questions, Submit disabled until answered, and a translatable `skipButtonText` appearance field.

## Current behavior

| SDK | Skip control on optional questions | Submit until answered | `skipButtonText` |
|-----|-----------------------------------|-----------------------|------------------|
| posthog-js (browser) | yes, incl. auto-submit | disabled | yes, default "Skip" |
| posthog-react-native | yes, incl. auto-submit | disabled | yes, default "Skip" |
| posthog-ios | yes, incl. auto-submit | disabled | yes, default "Skip" |
| posthog-android | yes, incl. auto-submit | disabled | yes, default "Skip" |
| posthog-flutter | via native SDK display appearance | via native SDK | carried on `PostHogDisplaySurveyAppearance` |

Sources: `packages/browser-common/src/surveys/components/QuestionTypes.tsx` and
`packages/react-native/src/surveys/components/QuestionTypes.tsx` (posthog-js#5995); posthog-ios
`QuestionTypes.swift` and `PostHogDisplaySurveyAppearance` (posthog-ios#1146); posthog-android
`SurveySheet.kt` and `PostHogDisplaySurveyAppearance` (posthog-android#1030); posthog-flutter
survey question widgets (posthog-flutter#758) resolving the native display appearance.

## Key decisions

- **A separate Skip control, not a relabeled Submit.** Every renderer keeps Submit showing the
  survey's own `submitButtonText` / `buttonText` and disables it until there is an answer, then adds a
  distinct low-emphasis Skip control. This keeps the submit affordance stable and makes skipping an
  explicit choice rather than an empty submit.
- **Reuse the existing "answered" definition.** "Until answered" means the same test the
  record-no-answer requirement already defines (not null; non-whitespace text; a non-empty list; a
  rating of `0` counts), so the two requirements cannot disagree on what counts as an answer.
- **Optional auto-submit questions get Skip too.** Before this work a question with
  `skipSubmitButton` had no submit affordance at all and so could not be skipped; every renderer now
  shows Skip on its own there.
- **`skipButtonText` is a new appearance field.** It mirrors `introScreenButtonText`: a label field,
  defaulting to "Skip" when blank or missing, translatable via `translations[lang].skipButtonText`,
  and carried unchanged through a display model so a host or wrapper renderer shows the same control.

## Scope

The requirement describes the Skip surface and the appearance field. It does not restate what a skip
records — that stays with **Skipped optional survey questions record no answer**, which this
requirement points at for the "answered" definition. No acceptance steps are added, because the
shared harness cannot render a question, read a rendered control, or build a display model today.
