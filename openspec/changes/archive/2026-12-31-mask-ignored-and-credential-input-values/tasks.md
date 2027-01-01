## 1. Verification

- [x] 1.1 Read the shipped posthog-js code at `origin/main` `959f536` rather than the PR summaries: `maskInputValue`/`shouldMaskInputValue` in `rrweb-snapshot/src/utils.ts`, `createIgnoreInputFn` and the input branch of `serializeElementNode` in `rrweb-snapshot/src/snapshot.ts`, the invalid-selector check in `rrweb/src/record/index.ts`, and the mutation and input observers
- [x] 1.2 Confirm `session-replay-privacy` has no existing text on ignored input values, credential `autocomplete`, cleared masked fields, or invalid privacy selectors
- [x] 1.3 Confirm the limits: `<select>` is excluded from both rules, a choice is still recorded for an ignored element, and only the `value` attribute is masked
- [x] 1.4 Confirm the posthog-js defaults the requirement relies on (`ignoreClass: 'ph-ignore-input'`, `maskInputOptions: { password: true, ...override }`)

## 2. Spec delta

- [x] 2.1 Write the added requirement with its scenarios and a reference to the shipped code and tests
- [x] 2.2 Record the Public signature(s) comment change as narrative alignment

## 3. Archive

- [x] 3.1 Sync the delta into `openspec/specs/session-replay-privacy/spec.md` and archive the change
