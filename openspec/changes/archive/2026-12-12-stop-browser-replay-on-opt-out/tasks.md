## 1. Spec delta

- [x] 1.1 Add one requirement to `opt-in`, **Browser opt-out stops session replay and opt-in records afresh**
- [x] 1.2 State the hand-over-then-stop order, the treatment of held data, the drop-before-buffer rule while opted out, the full-snapshot resume, and the cross-tab consent check
- [x] 1.3 Add the stop-and-keep, nothing-while-opted-out, full-snapshot-resume, explicit-stop and cleared-consent scenarios
- [x] 1.4 Narrow the "Browser consent APIs" interaction note and the replay wording in `optOut` step 5 / `optIn` step 4

## 2. Validation

- [x] 2.1 Check every requirement has at least one scenario (`openspec validate --specs --strict` where the CLI is installed)
- [x] 2.2 Sync the delta into `specs/opt-in/spec.md` and archive the change
