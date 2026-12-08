## 1. Spec delta

- [x] 1.1 Modify **AI event size and batching on capture v1** so capture drops an over-cap event
- [x] 1.2 Modify **Oversized AI events are sent without their content** so capture no longer strips

## 2. Prose alignment (applied at archive, outside the requirement-delta mechanism)

- [x] 2.1 Transport: capture drops an over-cap `$ai_*` event; remove the pending #145680 note

## 3. Validation

- [x] 3.1 Run `openspec validate --specs`
- [x] 3.2 Sync the delta into `openspec/specs/capture-ai/spec.md` and archive the change
