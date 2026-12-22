## Why

Every SDK with built-in survey UI adds a colon after the open choice of a single or multiple choice
question, so a choice written as "Other" is shown as "Other:". Survey authors cannot turn it off
([posthog-js#5946](https://github.com/PostHog/posthog-js/issues/5946)). The web and React Native
renderers do it in `MultipleChoiceQuestion`, posthog-ios in `MultipleChoiceOptions.swift`,
posthog-android in `ChoiceOptions.kt` and posthog-flutter in `survey_choice_button.dart`.
[posthog-js#6178](https://github.com/PostHog/posthog-js/pull/6178) removes it for web and React
Native, and the other renderers are making the same change.

The `surveys` spec says nothing about how a choice label is rendered, so each SDK made its own call.

## What Changes

- Add the **Open choice label is shown as written** requirement to the `surveys` capability.
- An SDK that renders built-in survey UI shows the open choice label exactly as the survey defines
  it, with no punctuation such as a trailing colon added.
- An author who wants a colon includes it in the choice text; it is kept and not doubled.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `surveys`: adds the **Open choice label is shown as written** requirement.

## Impact

Display only. An open choice written without a colon stops showing one. Surveys whose open choice
already ends in a colon show it once instead of twice on SDKs that appended one. Recorded responses
are unchanged: the open choice response is the text the respondent typed, not the label.
