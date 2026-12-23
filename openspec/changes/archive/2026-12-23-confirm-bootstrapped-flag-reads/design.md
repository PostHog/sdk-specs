## Context

A bootstrapped value is a value without a record: the SDK does not know its config version, rule or variant. The first flags response has the record, but the SDK uses it only when the application reads the flag again.

## Goals / Non-Goals

**Goals:**

- An application that reads a bootstrapped flag once is counted when a later flags response shows which variant the user saw.
- No exposure for a variant that the user did not see.

**Non-Goals:**

- An exposure without a flags response. The SDK cannot name the rule and variant from a value.
- Any change to config version 1 flags, to overrides, or to when an SDK requests flags.

## Decisions

### 1. Confirm the read when the response arrives

**Choice.** The SDK remembers the last tracked read of each flag that returned a bootstrapped value, and a response with a matching record emits the events of that read.

**Alternative.** Emit the exposure at the read, from the bootstrapped value. Rejected: the rule ID and variant key are missing, and the trigger never guesses them.

**Alternative.** Let the caller pass full records in `bootstrap`. This would emit the exposure at the read, and it also covers applications that never request flags. It is a larger public API change for both the server and the client SDKs, and it does not help applications that already bootstrap values.

### 2. Compare the value and the payload

**Choice.** The record confirms the read only with the same value and the same payload, compared as JSON values without regard to member order.

**Why.** Number and object values read as `true`, so two variants of such a flag differ only in their payload. The order of an object's members can differ between a server that evaluated the flag locally and the flags service.

### 3. Same distinct ID and groups for the read, the request and the response

**Choice.** A request that was made before an identity change does not confirm a read made after it, and a read from before the change is dropped.

**Why.** The record belongs to the identity that the request named. Another identity can get another variant with an equal value.

### 4. The event time is not fixed

**Choice.** The events MAY carry the time of the response.

**Why.** The time of the read is more exact, because analysis counts a user's conversions from the first exposure. In posthog-js an event with an earlier timestamp also moves the last activity of the session back, and that can end a session that is still active.

## Risks / Trade-offs

- [The user leaves before a response] → No exposure, as before this change.
- [A conversion between the read and the response] → It is before the first exposure, so analysis does not count it when the events carry the time of the response.
- [The assignment changed between the bootstrap and the response, and both variants have an equal value and payload] → The exposure names the variant of the response. The user saw the same experience in both.
