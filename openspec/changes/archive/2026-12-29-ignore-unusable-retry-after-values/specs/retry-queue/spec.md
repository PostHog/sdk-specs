## ADDED Requirements

### Requirement: A Retry-After value is honored only when it names a future wait

Wherever the SDK reads a `Retry-After` header, it SHALL honor the value only when the whole
trimmed header reads either as delta-seconds or as an HTTP-date that is still in the future. Any
other value SHALL be ignored: the retry then waits the SDK's own computed backoff, exactly as it
would for a response that carried no header at all. Ignoring a value SHALL NOT shorten a wait, skip
one, or raise an error to the caller. The header reaches the SDK from proxies and CDNs as well as
from PostHog, so a value the SDK cannot use is an ordinary case rather than a fault.

A value SHALL count as delta-seconds only when the entire value is a number. A value with trailing
text (`10 minutes`), a non-finite value (`nan`, `inf`, `-inf`), and a value that is not a number at
all SHALL be ignored. Allowed variation: an SDK MAY accept only whole seconds (posthog-js) or any
finite number (posthog-python); both read the whole value, never a numeric prefix of it.

A delta-seconds value of zero or less, and an HTTP-date at or before the current time, SHALL name no
wait. Such a value SHALL NOT move the retry earlier than the SDK's own backoff, whether the SDK
represents it as an absent wait (posthog-js, posthog-go) or clamps it to zero (posthog-python),
because `Retry-After` is a floor on the wait and not a replacement for the backoff.

An HTTP-date whose timezone is absent or unknown — the obsolete `asctime` form, or an RFC 5322 date
ending in `-0000` — SHALL be read as UTC rather than as the host's local time, so that a date the
endpoint meant as GMT is not shifted by the host's offset. Reading a date SHALL NOT raise: a
malformed date and a date so far out that it overflows the platform's date type SHALL both be
ignored like any other unusable value.

An honored value stays subject to the existing rules: it is a floor applied after jitter, and an SDK
that clamps `Retry-After` to its backoff ceiling still clamps it (see **Ingestion retry backoff is
jittered**). An SDK MAY additionally cap how long a single `Retry-After` can hold a queue — 5
minutes in posthog-js — so that an unbounded value from an intermediary cannot strand queued data.

#### Scenario: A value that is not a number is ignored
- **GIVEN** a retryable ingestion response whose `Retry-After` is `10 minutes`
- **WHEN** the SDK schedules the retry
- **THEN** it waits its own computed backoff for that attempt
- **AND** it does not read the value as 10 seconds

#### Scenario: A non-finite value is ignored
- **GIVEN** a retryable ingestion response whose `Retry-After` is `inf`, `-inf` or `nan`
- **WHEN** the SDK schedules the retry
- **THEN** it waits its own computed backoff for that attempt
- **AND** no unbounded or undefined wait reaches the retry schedule

#### Scenario: A negative or zero delay names no wait
- **GIVEN** a retryable ingestion response whose `Retry-After` is `-5` or `0`
- **AND** the SDK's computed backoff for that attempt is 400 milliseconds
- **WHEN** the SDK schedules the retry
- **THEN** it waits 400 milliseconds
- **AND** it does not retry immediately

#### Scenario: A date already in the past names no wait
- **GIVEN** a retryable ingestion response whose `Retry-After` is an HTTP-date one hour before the
  current time
- **WHEN** the SDK schedules the retry
- **THEN** it waits its own computed backoff for that attempt

#### Scenario: A date with an unknown timezone is read as UTC
- **GIVEN** a retryable ingestion response whose `Retry-After` is an RFC 5322 date 60 seconds in the
  future ending in `-0000`
- **AND** the host's local time is 5 hours behind UTC
- **WHEN** the SDK schedules the retry
- **THEN** it waits about 60 seconds
- **AND** the wait is not shifted by the host's offset from UTC

#### Scenario: A malformed or overflowing date is ignored
- **GIVEN** a retryable ingestion response whose `Retry-After` is an unparseable date, or a date so
  far in the future that it overflows the platform's date type
- **WHEN** the SDK schedules the retry
- **THEN** it waits its own computed backoff for that attempt
- **AND** the parse does not raise an error to the caller
