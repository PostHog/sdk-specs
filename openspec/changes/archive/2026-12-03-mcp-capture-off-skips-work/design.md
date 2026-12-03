## Overview

The options already exist in "Configuration". This change says what "off" means for the SDK's own
work, so the cost of a payload that is not sent does not depend on the payload's size.

## Key Decisions

- The rule lives in **Payload capture**, next to what the options govern, and points at
  "Observer-only instrumentation" for why: work on a discarded payload is avoidable latency.
- It lists the work by name (copy, serialize, sanitize, truncate) and scopes it to building
  `$mcp_parameters` and `$mcp_response`. "Does not send" was already true of an SDK that built the
  payload and dropped it.
- Work other requirements ask for is unchanged, and the list of it is examples, not a closed set:
  argument names for `$mcp_input_keys` and `$mcp_input_aliases_used`, the injected arguments, host
  callbacks that receive the request or the result, and an `isError` result's text while error
  message capture is on. A host that wants no failure text read turns that option off too.
- The SHALL covers `$mcp_parameters` and `$mcp_response` on `$mcp_tool_call`. For
  `$mcp_input_requests` it is a SHOULD: a round's requests are the server's own questions, small in
  practice, and posthog-go and posthog-rs serialize them before reducing them today.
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
