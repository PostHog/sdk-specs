## Why

Tool definitions can carry credentials.
A remote MCP tool holds `headers` and an `authorization` token, a Vercel AI SDK provider MCP tool holds the same under `args`, and a Gemini tool config can hold API keys, auth configs and headers.
PostHog's AI wrappers copy the tools a request sends into `$ai_tools`.

posthog-python and posthog-js already replace these credentials with `[REDACTED]`, and posthog-dotnet and posthog-elixir now do too.
`capture-ai` says nothing about it, so the next wrapper has no rule to follow and the compliance audit has nothing to check.

## What Changes

- Add one requirement to `capture-ai`, **AI wrappers redact tool credentials**, stating which tool entries qualify, which fields are replaced, the placeholder, that null or absent fields stay as they are, that function declarations and parameter schemas are never touched, and that the request sent to the provider and payloads passed to `capture_ai` directly are unchanged.
- Cover each rule with a scenario, including the `capture_ai` pass-through, the full AI capture flag and an entry the wrapper cannot read.
- Note in `Applicability` that the requirement binds SDKs shipping provider wrappers or an OpenTelemetry AI bridge that captures tool definitions.

## Impact

- Affected spec: `capture-ai`.
- SDKs that ship provider wrappers or an OpenTelemetry AI bridge that captures tool definitions are bound by the requirement: posthog-python, posthog-js, posthog-dotnet and posthog-elixir. posthog-go's OpenTelemetry bridge does not capture tool definitions.
  Per the shipped sources: posthog-js does not keep null credential fields as they are, and posthog-python does not cover the `mcp_server` type or normalise Gemini key spelling; the compliance audit records those as deviations.
