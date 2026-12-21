## Why

"Conversation anchoring" delivers a minted handle as a second text block, `{"conversation_id":"<handle>"}`,
appended to the tool result. Gemini reads only one text block of a result. On the first call of every
Gemini conversation it saw only the handle block and told the user the tool had returned nothing
(PostHog/posthog-js#6243). The calls after it were fine, because Gemini echoed the handle and the SDK
added no block. Claude and ChatGPT read every block, which hides the problem there.

PostHog/posthog-js#6248 fixes this in `@posthog/mcp` by adding the handle as a key of the tool's own
JSON object when the result is one text block holding a JSON object. The spec requires the separate
block, so that fix diverges from it. This change makes the fold the canonical delivery.

## What Changes

- **Conversation anchoring**: when a result's content is exactly one text block whose text is a JSON
  object without a top-level `conversation_id`, the SDK SHALL add `"conversation_id": "<handle>"` to
  that object. Every other key and value SHALL stay as the tool wrote it, and the SDK SHOULD leave the
  rest of the text unchanged by inserting the key before the closing brace. Every other result keeps
  the separate block, including an object that already has its own `conversation_id`, which the SDK
  SHALL NOT overwrite. A handle in either form counts as delivered.
- A scenario that does not name its tool's result uses a tool that returns one plain-text block, so the
  existing "last content block" checks of "Client conversation ids" and "Conversation anchoring" keep
  their meaning without being edited.
- Four new scenarios, in the spec and in `acceptance/public/mcp-analytics.feature`: a single
  JSON-object result carries the handle as a key, keeps a large integer exact, and records the handle
  in `$mcp_conversation_id`; an object with its own `conversation_id` keeps it and gets a separate block;
  a result with several blocks gets a separate block even when the first holds a JSON object; a result
  that is not a JSON object gets a separate block.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: the **Conversation anchoring** requirement.

## Impact

The fold is a SHALL, so every SDK that only appends the block is behind the spec until it changes:
posthog-python, posthog-go (`posthogmcpgo` and `posthogmcpsdk`), posthog-ruby, and posthog-rs.
posthog-js conforms once PostHog/posthog-js#6248 merges. An SDK that checks delivery by finding its
handle block in the result, as `posthogmcpgo` does, must also count a folded key as delivered, or it
drops the handle from the event. Results that are not a single JSON-object text block do not change.
