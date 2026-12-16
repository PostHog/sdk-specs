## 1. Spec delta

- [x] 1.1 Add one requirement to `flush`, **Server SDKs flush queued events when the process exits on its own**
- [x] 1.2 State the deadline, in-flight cancel, no-teardown and never-throw rules, and that runtimes without a hook get none
- [x] 1.3 Add the natural-exit, dead-endpoint, keeps-working and edge/serverless scenarios
- [x] 1.4 List each server SDK's hook and deadline under the `flush` spec's lifecycle behavior

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Run `openspec archive` to sync the delta into `specs/flush/spec.md` and archive the change
