## Why

The parameter and response capture options say what is sent, not what work is done. An SDK can build,
sanitize, and truncate `$mcp_parameters` and `$mcp_response` and then leave them out, and it conforms.
A host with large results that turned to the before-send hook, in an SDK without the options, paid
for that work on every call: about 120 ms of serialization and sanitizing for a 0.7 MB result that was
then deleted (PostHog/posthog-python#1346). Payload size is not bounded until "Event size bounds"
applies, so the cost grows with data the host has chosen not to send.

The spec also has no scenario for either option on a tool call, so nothing states that a call with
both off still sends its other properties.

## What Changes

- Modify the **Payload capture** requirement: with an option off the SDK sends no such payload and does
  not copy, serialize, sanitize, or truncate anything to build it.
- State that the before-send hook, which runs after that work, is not how an SDK implements either
  option.
- Add a scenario: with both options off, a call is recorded without either payload.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: the **Payload capture** requirement.

## Impact

No default changes and no event changes. posthog-go and posthog-rs already skip serializing
`$mcp_response` and sanitizing `$mcp_parameters`, but each still parses or clones the argument map
with parameter capture off, which this rule asks them to stop. posthog-python gains the options with
this behavior. An SDK that adds the options later cannot implement them by dropping properties from a
built event.
