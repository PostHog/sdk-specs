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
  value already shared across all SDKs and all question types. It also gives branching one way to
  recognize a skip on every SDK: a null response to an optional question.
- **Define an answer as well as the skip value.** Changing the Skip action alone leaves older SDK
  versions, empty optional submits, and wrapper renderers that still send `""`. A single "answered"
  test (not null, non-blank text, non-empty list) makes `$survey_partially_completed` agree with how
  survey results already count answers, whichever renderer produced the value.
- **Normalize what a wrapper passes in.** Flutter hands responses to the native SDKs, which build the
  events. Recording a wrapper's blank text or empty list as unanswered keeps the event the same
  whichever UI rendered the survey, and does not depend on every wrapper version being updated.
- **A skip never follows a response-based branch.** A response-based branch is chosen by the
  answer, and a skip has none. posthog-js and posthog-android look the null response up among the
  choices, miss, and fall back to the open choice's branch for a single choice question with an
  open choice. Moving on to the next question matches what an unmapped answer
  already does, and what iOS does with a nil response. Ending the survey after the last question
  keeps a skip from routing past it.
- **No partial-response event until there is an answer.** With `enable_partial_responses`, every SDK
  sends `survey sent` with `$survey_completed: false` after each question, and the results queries
  keep the latest response event per `$survey_submission_id`. An intermediate event with no answers
  would still show up as an empty response row even after the dismiss is reported as not partially
  completed, so the SDK does not send one until something is answered. Filtering empty rows on the
  server would also work, but it needs the surveys owners and would not fix events already sent to
  destinations, exports and webhooks.
- **`survey abandoned` follows the same rule.** posthog-js sets `$survey_partially_completed` on
  `survey abandoned`, and the results queries count abandoned events like dismissed ones.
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

Open SDK pull requests already close some of them, as noted.

- **posthog-js (browser and React Native)** records `""` and `[]` on skip and empty submit, and
  `surveyHasResponses` counts them as answers, on `survey dismissed` and `survey abandoned`.
- **posthog-js (browser and React Native)** sends a skipped single choice question with an open
  choice down the open choice's branch, and React Native moves past the last question on a skipped
  optional rating. Fixed in [posthog-js#6031](https://github.com/PostHog/posthog-js/pull/6031).
- **posthog-flutter** records `''` for a skipped open text question. Fixed in
  [posthog-flutter#758](https://github.com/PostHog/posthog-flutter/pull/758).
- **posthog-ios** and **posthog-android** count a blank text answer passed in by a wrapper renderer
  as an answer. Fixed in [posthog-ios#1146](https://github.com/PostHog/posthog-ios/pull/1146) and
  [posthog-android#1030](https://github.com/PostHog/posthog-android/pull/1030).
- **posthog-android** sends a skipped single choice question with an open choice down the open
  choice's branch. Fixed in [posthog-android#1030](https://github.com/PostHog/posthog-android/pull/1030).
- **posthog-js**, **posthog-ios** and **posthog-android** send an intermediate `survey sent` with
  partial responses enabled even when nothing has been answered yet.

## Open Questions

None.
