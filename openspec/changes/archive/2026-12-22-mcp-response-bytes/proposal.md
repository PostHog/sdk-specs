## Why

A tool can succeed on every call and still hurt the agent by returning too much, which fills its context.
Nothing in the events shows that today. `$mcp_response` is cut to the event's limits, so its length says
little about a large result, and a host that turns response capture off sends nothing to measure. The
size can only be recorded when the call happens.

## What Changes

- Add `$mcp_response_bytes` to `$mcp_tool_call`: the UTF-8 bytes of the compact JSON of the result's
  `content` and `structuredContent`, before redaction and truncation and without the SDK's conversation
  handle.
- Record it for `isError` results and count binary content at its base64 length. Leave it out when there
  is no result or it cannot be serialized.
- **Record it with response capture off, rounded up to 1,024 bytes.** This adds one coarse number per
  call to what is collected from hosts that turned response capture off. The exact size would reveal
  short answers, such as `true` or `false`.
- Say in "Payload capture" that measuring is not part of the work that option skips.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: a new **Response size** requirement, and the **Payload capture** requirement.

## Impact

One new optional property; no event, default, or existing property changes. With response capture off, an
SDK that did not read the result now serializes it once. posthog-js and posthog-python implement it in
their own PRs. posthog-go, posthog-rs, and posthog-ruby do not have it yet.
