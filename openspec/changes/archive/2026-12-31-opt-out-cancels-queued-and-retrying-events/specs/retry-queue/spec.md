# Spec Delta

## MODIFIED Requirements

### Requirement: Durable queue retention is independent from flush retry scheduling

When an SDK owns a bounded durable queue, it MUST retain the affected queue entries after a retryable delivery failure, including when the failure-driven flush sequence exhausts its retry-count budget. Exhausting that budget MAY end the active sequence, but MUST NOT delete or clear queued entries.

A durable queue entry MAY be removed only when its exact entry is acknowledged successfully, it receives a terminal non-retryable disposition, capacity eviction selects it, or an explicit documented lifecycle operation clears it (such as `optOut()`, per `opt-in`). Retry attempts MUST use bounded backoff, and later independent flush triggers MUST be able to retry retained entries subject to the current cooldown.

#### Scenario: Pre-response transport failures exceed the retry budget
- **GIVEN** a bounded durable queue containing event "Keep Me"
- **AND** the normal retry-count budget permits 2 retries after the initial ingestion attempt
- **WHEN** 3 attempts fail with a recognized transient transport error before any HTTP response
- **THEN** event "Keep Me" remains durably queued
- **AND** ending the active retry sequence does not clear any queued entry

#### Scenario: Retryable HTTP failures exceed the retry budget
- **GIVEN** a bounded durable queue containing event "Retry Later"
- **AND** the normal retry-count budget permits 2 retries after the initial ingestion attempt
- **WHEN** 3 attempts receive HTTP 503
- **THEN** event "Retry Later" remains durably queued
- **WHEN** a later independent flush receives HTTP 200
- **THEN** event "Retry Later" is delivered and removed
