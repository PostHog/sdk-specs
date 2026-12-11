## 1. Spec delta

- [x] 1.1 Modify **Payload privacy** in `mcp-analytics` to read a relative URL reference as a URL
- [x] 1.2 State how a scheme-relative reference and a reference carrying fields are found
- [x] 1.3 State that a reference with neither, and any match with nothing to redact, is unchanged
- [x] 1.4 Cover each of the above with a scenario

## 2. Validation

- [x] 2.1 Check the delta against the shipped posthog-go and posthog-python sanitizers
- [x] 2.2 Record posthog-js's scheme-only URL pass as a deviation in the proposal
- [x] 2.3 Sync the delta into `specs/mcp-analytics/spec.md` and archive the change
