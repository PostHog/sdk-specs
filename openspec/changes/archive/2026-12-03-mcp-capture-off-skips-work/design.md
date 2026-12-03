## Overview

The options already exist in "Configuration". This change says what "off" means for the SDK's own
work, so the cost of a payload that is not sent does not depend on the payload's size.

## Key Decisions

- The rule lives in **Payload capture**, next to what the options govern, and points at
  "Observer-only instrumentation" for why: work on a discarded payload is avoidable latency.
- It lists the work by name (read, copy, serialize, sanitize, truncate). "Does not send" was already
  true of an SDK that built the payload and dropped it.
- What the SDK reads from the arguments for other properties is unchanged. `$mcp_input_keys` needs the
  top-level argument names, and the injected arguments (intent, model, conversation handle) are read
  as before. Their cost does not grow with the values.
- The response capture rule covers `$mcp_response` on `$mcp_tool_call`. Reading whether a result is an
  error, or which kind of input a round asks for, stays: those are single fields, not the content.
- No scenario asserts that work was skipped. Sent events cannot show it, so each SDK proves it in its
  own tests. The added scenario covers what events can show.
- The error message capture option is left alone. Its text is bounded at 2,048 characters, and the
  SDK still needs the error for its type and status.

## Alternatives Considered

- **Leave it to each SDK.** Rejected: the before-send hook is documented in "Payload privacy" as a way
  to keep payloads out, so an SDK author could reasonably implement the options the same way.
- **Put the rule in "Observer-only instrumentation".** That requirement is about when work happens
  relative to the response. On a single-threaded runtime, work after the response still delays the
  next request, so the rule has to be that the work does not happen.

## Open Questions

None.
