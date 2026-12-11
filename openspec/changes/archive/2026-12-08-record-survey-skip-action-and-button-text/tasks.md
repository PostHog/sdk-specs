## 1. Spec delta

- [x] 1.1 Add the **Optional survey questions offer a Skip action** requirement to the `surveys`
      delta
- [x] 1.2 Define which question types get a Skip control, that optional auto-submit questions get
      one, and that required and link questions do not
- [x] 1.3 Define that Submit is disabled until the question is answered and keeps the survey's own
      button text, reusing the existing "answered" definition
- [x] 1.4 Define the `appearance.skipButtonText` field: default "Skip" when blank or missing,
      per-language translation, and carry-through on a display model for host and wrapper renderers

## 2. Acceptance coverage

- [x] 2.1 Reviewed `acceptance/private/surveys.feature`; no steps added, because the shared harness
      has no step to render a question, read a rendered control, or build a display model, and no SDK
      adapter exposes one today (the same gap the record-no-answer change recorded)

## 3. Validation

- [x] 3.1 Check the delta against posthog-js, posthog-react-native, posthog-ios, posthog-android and
      posthog-flutter
- [x] 3.2 Sync the delta into `openspec/specs/surveys/spec.md` and archive the change
