## ADDED Requirements

### Requirement: Capture v1 client lanes flush when queued bytes reach the byte target

A client SDK that delivers events through capture v1 SHALL treat the lane's byte target — the at
most 5 MiB of event bytes defined by **Capture v1 batches are byte-aware and server SDKs never
shrink them after a 413** — as a flush trigger as well as a batch boundary. When the bytes queued
on a capture v1 lane reach that target, the SDK SHALL flush the lane without waiting for
`flushAt` or `flushInterval`, and without a further public SDK call. The count and timer triggers
still apply unchanged, as does an explicit `flush()`.

The trigger SHOULD be evaluated against the per-event byte sizes the batcher already tracks for
the byte-aware batch boundary. An SDK whose queue stores events unserialized MAY instead size each
queued event once for this check, after the `capture()` call that queued it has returned, and
serialize it again at flush,
rather than hold the serialized form in memory until the flush.
The SDK MAY defer the check until the current `capture()` call has returned — for example on a
zero-delay timer — so that sizing is not paid on the caller's thread, provided the flush still
happens without any further public SDK call.

The trigger changes when a flush starts, not how it is split: the byte-aware batch boundary still
closes each request at the target, so a lane holding more than one target's worth of bytes is
sent as several requests rather than one oversized one.

A server SDK is NOT required to add this trigger. Its lanes are held in memory and bounded by
count, and posthog-node keeps the count-only trigger; a server SDK MAY adopt the byte trigger.
A wrapper SDK that delegates batching to an underlying platform SDK inherits that SDK's trigger
and implements nothing of its own.

#### Scenario: Queued bytes reaching the target flush before flushAt
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key", flush at 100 and a flush interval of "10 minutes"
- **WHEN** capture is called sequentially 3 times with an event named "big-{index}" whose serialized size is about 2 MiB
- **THEN** at least 1 capture request should have been received without a further public SDK call and before the flush interval elapses
- **AND** no received request body should exceed the SDK's byte target plus envelope overhead

#### Scenario: A lane below the byte target waits for the count or timer trigger
- **GIVEN** a fresh SDK acceptance test harness
- **AND** persistent storage is empty
- **AND** the mock PostHog server is reset
- **AND** the SDK is initialized with token "phc_test_key", flush at 100 and a flush interval of "10 seconds"
- **WHEN** capture is called sequentially 2 times with an event named "big-{index}" whose serialized size is about 2 MiB
- **THEN** no capture request should have been received
- **AND** after the SDK clock advances by "10 seconds" the events "big-0" and "big-1" should have been received
