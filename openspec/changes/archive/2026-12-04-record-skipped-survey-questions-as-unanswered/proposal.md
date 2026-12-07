## Why

Every SDK with built-in survey UI is adding a separate Skip action for optional questions
([posthog-js#5995](https://github.com/PostHog/posthog-js/pull/5995) for browser and React Native,
[posthog-ios#1146](https://github.com/PostHog/posthog-ios/pull/1146),
[posthog-android#1030](https://github.com/PostHog/posthog-android/pull/1030),
[posthog-flutter#758](https://github.com/PostHog/posthog-flutter/pull/758)). They do not agree on
what a skip records. The iOS and Android renderers record no answer for every question type. The
browser, React Native and Flutter renderers record `""` for a skipped open text question, and the
browser and React Native record `[]` for a skipped multiple choice question. Those were already
the values an empty optional submit sent before Skip existed.

The difference is visible in data. Every SDK computes `$survey_partially_completed` on
`survey dismissed` as "some response is not null", so `""` and `[]` count as answers. A respondent
who skips an optional open text question and then closes the survey is reported as a partial
response on browser, React Native and Flutter, and as no response on iOS and Android. PostHog's
survey results include dismissed events with `$survey_partially_completed: true` as response rows,
so that respondent appears as an empty response row on some platforms only. Flutter also delegates
to the native SDKs, which wrap its `""` as a text answer, so the same iOS device reports
differently depending on which UI rendered the survey.

The `surveys` spec says nothing about skipped questions, so each SDK made its own call.

## What Changes

- Add the **Skipped optional survey questions record no answer** requirement to the `surveys`
  capability.
- A skipped or empty optional question records null for every question type, never `""`, `[]` or
  another placeholder, and Skip discards an answer already entered.
- Define an answer: not null, text with a non-whitespace character, or a list with at least one
  choice. A rating of `0` is an answer.
- Blank text and empty lists are recorded as unanswered, including when a host or wrapper renderer
  passes them to the SDK.
- `$survey_partially_completed` on `survey dismissed` and `survey abandoned` is true only when at
  least one question has an answer.
- With partial responses enabled, no intermediate `survey sent` goes out until a question has an
  answer.
- A skip never follows a response-based branch: it moves to the next question, or ends the survey
  after the last one.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `surveys`: adds the **Skipped optional survey questions record no answer** requirement.

## Impact

Wire format: browser, React Native and Flutter stop sending `""` for a skipped or empty optional
open text question, and browser and React Native stop sending `[]` for a skipped or empty optional
multiple choice question. Those properties become null or absent, which PostHog's survey results
already treat as unanswered: per-question counts and summaries ignore blank text and empty lists.
`$survey_partially_completed` becomes false for a dismissed survey whose only interactions were
skips, so those respondents stop appearing as empty partial response rows. iOS and Android
renderers already behave this way; their partial-completion check gains the blank-text and
empty-list rule, which matters for responses a wrapper renderer passes in.

Surveys with partial responses enabled stop sending an intermediate `survey sent` for respondents
who skip without answering, and a skipped single choice question with an open choice stops
following the open choice's branch on SDKs that did.
