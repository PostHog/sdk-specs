## Why

"Arguments the SDK injects" requires a handle-free client's listing to leave out both `conversation_id`
and the optional `_mcp_instructions` output-schema declaration. Some MCP frameworks, such as the
Python MCP SDK 1.x, validate every client's tool result against the schema of the latest listing,
whichever client requested it. On those frameworks a handle-free listing without the declaration makes
the next result that mirrors a handle into `structuredContent` fail validation, or forces the SDK to
stop mirroring for every client. An SDK on such a framework cannot follow the rule without breaking
another client.

## What Changes

- **Arguments the SDK injects**: a handle-free listing SHALL still leave out `conversation_id`. It
  SHOULD leave out the `_mcp_instructions` declaration, and MAY keep it where the framework validates
  results against the latest listing's schema for every client. The property is optional and never
  filled for a handle-free client, so that client's results do not change.

No scenario changes: "Only a handle-free client's listing has no conversation_id argument" checks only
`conversation_id`.

## Capabilities

### New Capabilities

### Modified Capabilities

- `mcp-analytics`: relaxes the handle-free listing rule for the `_mcp_instructions` declaration.

## Impact

- posthog-python declares `_mcp_instructions` in every listing so that mcp 1.x keeps validating other
  clients' mirrored handles (PostHog/posthog-python#1193). Other SDKs need no change.
