## 1. Spec delta

- [x] 1.1 Add the `mark-user-activity` capability with the public API, session and replay effects
- [x] 1.2 State the visibility, capture, identity and throttle guards, and the label-shaped `reason` rule
- [x] 1.3 Modify the `session-replay-ingestion-controls` interaction hold to list an accepted activity mark as a release reason, and to say an ignored mark is not one
- [x] 1.4 Add the capability row to the README table

## 2. Validation

- [x] 2.1 Run `openspec validate --specs --strict`
- [x] 2.2 Sync the delta into `openspec/specs/` and archive the change
