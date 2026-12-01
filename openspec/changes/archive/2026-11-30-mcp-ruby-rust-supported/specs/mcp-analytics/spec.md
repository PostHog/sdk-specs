## MODIFIED Requirements

### Requirement: Event schema stability

A release SHALL NOT rename or remove an event or property this spec defines, change its type, or
change which requests emit an event, once its SDK has had a stable release (`@posthog/mcp` 1.0.0, the
`posthog.mcp` release that declares it, the first posthog-ruby release after 3.37.1 that declares
`PostHog::MCP` supported, and the first posthog-rs release after 1.9.0, which declares `posthog::mcp`
supported). It MAY add events, properties, and enumerated values, and redact,
cut, or drop values per "Payload privacy" and "Event size bounds". It MAY break these to meet a rule of
this spec it did not meet before, and SHALL say so in its release notes.

#### Scenario: A later release keeps every name, type, and count
- **GIVEN** an MCP server instrumented by one SDK release, and the same server instrumented by a later release
- **WHEN** an MCP client makes the same requests against each
- **AND** the SDK is flushed
- **THEN** the later release should send every event the earlier one sent, as many times
- **AND** every property the earlier release sent should be sent with the same type, unless "Event size bounds" dropped it
