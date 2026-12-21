## Why

The capture-ai contract fixes the SDK's per-event limit at 8 MiB and lets the option only lower it, while capture accepts AI events up to 12000000 bytes of `properties` and raises it per project. A fixed SDK number needs a release each time the server cap moves, and a wrong SDK limit can lose a whole event, because capture drops an over-cap AI event rather than removing its content.

## What Changes

- Capture reports the project's cap in the `PostHog-Max-Event-Bytes` response header and adds optional `limit` and `size` to an `ai_event_too_big` drop entry. The SDK learns the cap from both.
- The effective limit starts at 12000000 bytes and follows the learned cap. The option means the largest AI event the caller wants to send, range 1 to 48000000, and a learned cap below it wins.
- An AI event refused for size (an `ai_event_too_big` drop, or a 413 for a request carrying one event) is stripped of its content and resent once with the same uuid.
- SDKs ignore unknown `results` entry fields.
- Client SDKs persist the learned cap per project token.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `capture`: **Per-event results drive what is resent and what is reported** names the optional `limit` and `size` fields and tells SDKs to ignore unknown entry fields.
- `capture`: **Capture v1 request headers** notes the AI size resend as the one addition to a retry.
- `retry-queue`: **Capture v1 status classification and attempt budget** makes a single-event AI `413` and the size resend an exception to terminal `413` and the attempt budget.
- `event-batcher`: **Capture v1 batches are byte-aware and server SDKs never shrink them after a 413** adds the same single-AI-event `413` exception.
- `capture-ai`: **AI lane configuration is scoped to the AI lane**, **AI event size and batching on capture v1** and **Oversized AI events are sent without their content** change as above; **The AI per-event cap follows the project's cap reported by capture** is new.

## Impact

Contract only. SDK implementations follow in their own repositories. Old SDKs keep working: both capture additions are additive.
