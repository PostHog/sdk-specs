## 1. Spec delta

- [x] 1.1 Add exactly one requirement to `capture-ai`, **AI wrappers redact tool credentials**
- [x] 1.2 State which tool entries qualify and which fields are replaced
- [x] 1.3 State that null or absent fields, function declarations and parameter schemas stay as they are
- [x] 1.4 State that the provider request and direct `capture_ai` payloads are unchanged
- [x] 1.5 Cover each of the above with a scenario
- [x] 1.6 Note in `Applicability` that the requirement binds SDKs shipping provider wrappers or an OpenTelemetry AI bridge

## 2. Validation

- [x] 2.1 Check the delta against the shipped posthog-python, posthog-js, posthog-dotnet and posthog-elixir sources
- [x] 2.2 Sync the delta into `specs/capture-ai/spec.md` and archive the change
