## 1. Spec delta

- [x] 1.1 Add one requirement to `flush`, **A failing flush stops instead of draining events its own error handling captures**
- [x] 1.2 State the bounded-drain, no-nested-flush, no-empty-batch, reported-failure, serialization-error and shutdown rules
- [x] 1.3 Add the stopped-flush, re-entrant-flush and recovered-delivery scenarios
- [x] 1.4 Correct the Ruby and PHP `flush` surface variants and the Ruby `shutdown` surface variant

## 2. Validation

- [x] 2.1 Check the delta against the shipped posthog-php and posthog-ruby behavior
- [x] 2.2 Sync the delta into `specs/flush/spec.md` and `specs/shutdown/spec.md` and archive the change
