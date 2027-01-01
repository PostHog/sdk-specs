## 1. State the mobile sensitive-field masking floor

- [x] 1.1 Add **Mobile replay masks fields tagged as secret or personal data** to
      `session-replay-privacy`, with the category list, the tag matching rules, empty-field masking
      and unmask-marker precedence.
- [x] 1.2 Point Behavior item 7 and the masking precedence line under **Concurrency & ordering
      guarantees** at the new requirement.
- [x] 1.3 Record the Jetpack Compose and posthog-unity gaps as named divergences rather than
      widening or weakening the rule.

## 2. Archive

- [x] 2.1 Archive the change so the canonical specs are synced in the same PR.

## 3. Follow-ups outside this change

- [ ] 3.1 posthog-android detects only `SemanticsProperties.Password` on Jetpack Compose text
      fields; the other categories need a way to read the content type or keyboard type through
      semantics.
- [ ] 3.2 posthog-unity implements the rule for the frames it captures itself.
- [ ] 3.3 Decide whether birth date and gender should become a SHALL, which needs posthog-ios to
      add the matching content types to `sensibleTypes`.
