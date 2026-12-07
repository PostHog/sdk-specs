## 1. Spec delta

- [x] 1.1 Add the **Skipped optional survey questions record no answer** requirement to the
      `surveys` delta
- [x] 1.2 Define the skip value, what counts as an answer, and when `$survey_partially_completed` is
      true
- [x] 1.3 Cover responses passed in by a host or wrapper renderer
- [x] 1.4 Apply the partial-completion rule to `survey abandoned`, hold intermediate partial
      responses until an answer exists, and define where a skip goes under response-based branching

## 2. Acceptance coverage

- [x] 2.1 Reviewed `acceptance/private/surveys.feature`; no steps added, because the shared harness
      has no step to skip a question or to drive a multi-question survey, and no SDK adapter exposes
      one today

## 3. Validation

- [x] 3.1 Check the delta against posthog-js, posthog-react-native, posthog-flutter, posthog-ios,
      posthog-android and PostHog's survey results queries
- [x] 3.2 Sync the delta into `openspec/specs/surveys/spec.md` and archive the change
