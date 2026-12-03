## Overview

A round has two halves: what the server asks, and what the user answers. The server's half is like a
tool result, so it is captured like `$mcp_response`. The user's half is reduced to the choice the
protocol already names, so it never carries what the user typed.

## Key Decisions

- **Keep only `action` from an answer.** `accept`, `decline`, and `cancel` answer the question a server
  owner asks about a confirmation: did the user go ahead. A form's `content` is free text typed by a
  person. The personal data pass recognizes emails, phone numbers, and card numbers, but not names or
  addresses, so redacting `content` cannot make it safe, and nothing needs it. Roots and sampled
  messages have no `action` and become `{}`: the key still shows that the request was answered.
- **Sanitize the question as free text.** The server writes `message`, but often from the user's data
  ("Send the invoice to ada@example.com?"). The personal data pass costs little on one string and
  catches the common cases. It runs on the message as received, before the URL pass: that pass
  percent-encodes `@`, after which the email pattern no longer matches (found in review of
  posthog-python#1305).
- **Treat the rest of an elicitation like `$mcp_response`.** The schema and the URL of a URL-mode
  elicitation are server output, and get the credential passes only, as tool results do. Response capture
  governs them, so no new option is needed. With it off, `method` and `mode` still say what kind of input
  the round asked for.
- **Keep only the `method` of any other request.** A sampling request is a prompt built from the
  conversation: the kind of text dropped from answers, and the part most likely to hit the size bound.
- **Drop a form's pre-filled values.** A server fills `default` with the user's details, so a default is
  an answer the user has not typed yet. It is dropped for the same reason as `content`: masking misses
  names and addresses, and the question is clear without it.
- **Do not read a question's name as a secret.** A server may name a question `password`. Matching that
  name against the key list would hide the user's choice, which holds no secret, so the list applies only
  inside each entry.
- **Put the choices on whatever the retry produces.** A retry that completes or fails the call is a
  `$mcp_tool_call`; a retry that asks again is another `$mcp_input_required`. Each carries the answers
  to the round before it.
- **Send `$mcp_parameters` on the round.** A round is triggered by a request with arguments, and the
  arguments often explain the question (which project the confirmation is about). It follows the
  parameter capture option.

## Alternatives Considered

- **Capture the answers' content with redaction.** Rejected: pattern-based redaction misses names and
  addresses, which forms often ask for.
- **A new option for round content.** Rejected: response capture already governs server output, and
  the answers are never captured, so there is nothing for a new option to control.
- **Link a round to its retry with a derived key**, such as a hash of the session, tool name, and
  arguments, or of `requestState`. Rejected: MCP has no call id. A derived key is wrong when a client
  changes the arguments or a framework seals `requestState` differently on the way out and back in.
  Rounds and their call are ordered by session and tool until the protocol carries an id.

## Open Questions

None.
