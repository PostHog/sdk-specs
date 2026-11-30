## Why

The MCP Analytics team took ownership of the Ruby and Rust MCP SDKs on 2026-11-30, so both move from
Experimental to Supported for GA on 2026-12-01 (PostHog/posthog-ruby#405, PostHog/posthog-rs#416,
PostHog/posthog.com#21880). The spec still says posthog-ruby has no MCP package, and "Event schema
stability" binds only `@posthog/mcp` and `posthog.mcp`. A supported SDK that can still rename or drop
an event breaks the insights built on it, so the Ruby and Rust packages take on the same rule.

## What Changes

- **Applicability**: posthog-ruby ships `PostHog::MCP` (inside `posthog-ruby`, adapter for the `mcp`
  gem).
- **Event schema stability**: also binds `PostHog::MCP` and `posthog::mcp`, from the posthog-ruby and
  posthog-rs releases that declare them supported. Both SDKs are past 1.0 already, so the binding
  release is the one that declares the package supported, as with `posthog.mcp`.

## Capabilities

### New Capabilities

_None._

### Modified Capabilities

- `mcp-analytics`: **Applicability** and **Event schema stability**.

## Impact

From those releases on, posthog-ruby and posthog-rs SHALL NOT rename or remove an `$mcp_*` event or
property, change its type, or change which requests emit an event. They keep the existing escape
hatch: a release MAY break this to meet a rule of the spec it did not meet before, and says so in its
release notes. Neither SDK conforms fully today, so their known gaps stay fixable.

The posthog-ruby compliance file no longer treats `lib/posthog/mcp/` as outside every spec. Its next
audit adds the MCP Analytics row. posthog-rs has no compliance file yet.
