## 1. Spec delta

- [x] 1.1 Add the "Replay requests are byte-bounded at the replay byte target" requirement to `event-batcher`

## 2. Prose alignment (applied at archive, outside the requirement-delta mechanism)

- [x] 2.1 Name the replay byte target in the `event-batcher` behavior list's request-size line

## 3. Validation

- [x] 3.1 Run `openspec validate cap-replay-requests-at-the-byte-target --strict`
- [x] 3.2 Archive the change, syncing the delta into `specs/event-batcher/spec.md`
- [x] 3.3 Run `openspec validate --specs --strict`
