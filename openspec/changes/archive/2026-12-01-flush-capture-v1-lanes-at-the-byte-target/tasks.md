## 1. Spec delta

- [x] 1.1 Add the "Capture v1 client lanes flush when queued bytes reach the byte target" requirement to `event-batcher`
- [x] 1.2 Name the byte trigger in the `event-batcher` behavior list

## 2. Validation

- [x] 2.1 Run `openspec validate flush-capture-v1-lanes-at-the-byte-target --strict`
- [x] 2.2 Archive the change, syncing the delta into `specs/event-batcher/spec.md`
- [x] 2.3 Run `openspec validate --specs --strict`
