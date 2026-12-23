## 1. Spec delta

- [x] 1.1 Add exactly one requirement to `capture-ai`, **Streamed tool calls are assembled per call**
- [x] 1.2 State how a tool-call delta is routed to a call, with and without an `index`
- [x] 1.3 State that a call started without an `index` keeps a key a later `index` cannot collide with
- [x] 1.4 State how a call's `id`, type, name and arguments are built from its deltas, and the captured shape
- [x] 1.5 Cover each routing rule with a scenario
- [x] 1.6 Note in `Applicability` which SDKs the requirement binds

## 2. Validation

- [x] 2.1 Check the delta against the shipped posthog-python, posthog-js and posthog-dotnet sources
- [x] 2.2 Record the posthog-dotnet corner-case difference in the proposal for human review
- [x] 2.3 Sync the delta into `specs/capture-ai/spec.md` and archive the change
