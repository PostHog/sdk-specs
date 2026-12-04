## Overview

A skip is the respondent declining to answer, so it records the same thing as a question that was
never shown an answer: null. The requirement takes the iOS and Android renderers' behavior as the
winner and adds one shared definition of "answered" that every SDK uses for
`$survey_partially_completed`, so a blank value cannot make a dismissed survey look partially
answered.

## Current behavior

| SDK | Skipped open text | Skipped multiple choice | Skipped rating / single choice | Partial-completion check |
|-----|-------------------|-------------------------|--------------------------------|--------------------------|
| posthog-js (browser) | `""` | `[]` | null | `surveyHasResponses`: any value not nullish |
| posthog-react-native | `""` | `[]` | null | same `@posthog/core` helper |
| posthog-flutter | `''`, wrapped by the native SDK as a text answer | null | null | delegated to the native SDK |
| posthog-ios | nil | nil | nil | `surveyHasResponses`: any response value not nil |
| posthog-android | null | null | null | `surveyHasResponses`: any response value not null |

Sources: `packages/browser-common/src/surveys/components/QuestionTypes.tsx` and
`packages/react-native/src/surveys/components/QuestionTypes.tsx` (posthog-js#5995),
`packages/core/src/surveys/events.ts`; posthog-flutter `open_text_question.dart`,
`choice_question.dart`, `rating_question.dart` (posthog-flutter#758), the Flutter bridges
`PostHogFlutterSurveysDelegate.kt` and `PosthogFlutterPlugin.swift`; posthog-ios
`QuestionTypes.swift` (posthog-ios#1146) and `PostHogSurveyIntegration.swift`; posthog-android
`SurveySheet.kt` (posthog-android#1030) and `PostHogSurveysIntegration.kt`.

PostHog's survey results (`products/surveys/backend/responses/`) count an open text answer only
when `length(trim(...)) > 0` and a multiple choice answer only when the list is not empty, but
include `survey dismissed` events with `$survey_partially_completed = true` as response rows.

## Key Decisions

- **Null, not an empty value.** The response properties describe what the respondent answered, and
  a skip answers nothing. Null is what every SDK already records for a skipped rating or single
  choice question, and what the iOS and Android renderers record for every type, so it is the only
  value already shared across all SDKs and all question types. It also matches the branching rule,
  which treats a nullish response to an optional question as a skip.
- **Define an answer as well as the skip value.** Changing the Skip action alone leaves older SDK
  versions, empty optional submits, and wrapper renderers that still send `""`. A single "answered"
  test (not null, non-blank text, non-empty list) makes `$survey_partially_completed` agree with how
  survey results already count answers, whichever renderer produced the value.
- **Normalize what a wrapper passes in.** Flutter hands responses to the native SDKs, which build the
  events. Recording a wrapper's blank text or empty list as unanswered keeps the event the same
  whichever UI rendered the survey, and does not depend on every wrapper version being updated.
- **A rating of `0` is an answer.** NPS and 0-10 scales start at `0`, so the test is "not null",
  not "truthy".
- **Null or omitted.** PostHog's survey results read a null property and an absent one the same
  way, so the requirement allows either.

## Alternatives Considered

- **Keep `""` and `[]` and only change the partial-completion check.** Rejected: it fixes
  `$survey_partially_completed` but leaves the response properties different across SDKs, so
  exports and custom insights on `$survey_response_<id>` still see `""` from some platforms and null
  from others.
- **Make `""` the canonical skip value for open text.** Rejected: it would need iOS and Android to
  change, multiple choice would still need its own placeholder, and it keeps a skip
  indistinguishable from an answered-but-blank value in the event.

## Known SDK Gaps

These are SDK follow-ups, not spec changes.

- **posthog-js (browser and React Native)** records `""` and `[]` on skip and empty submit, and
  `surveyHasResponses` counts them as answers.
- **posthog-flutter** records `''` for a skipped open text question.
- **posthog-ios** and **posthog-android** count a blank text answer passed in by a wrapper renderer
  as an answer.

## Open Questions

None.
