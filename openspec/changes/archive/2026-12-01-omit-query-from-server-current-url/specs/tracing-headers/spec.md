## ADDED Requirements

### Requirement: Server request metadata omits the query string

Server middleware and request helpers SHALL NOT include the request's query string in a
`$current_url` they derive from an incoming request. Query strings carry values the application did
not choose to send to PostHog, such as reset tokens, OAuth codes and email addresses. Leaving out
the query SHALL NOT otherwise change the scheme, host or path the integration puts in
`$current_url`, except that a percent-encoded `?` or `#` in the request path SHALL stay encoded: an
encoded `%3F` is part of the path, not the start of a query, so an integration whose framework
exposes only a decoded path uses the raw path or re-encodes it. `$request_path` and `$pathname`
likewise exclude the query; this requirement does not govern whether they are percent-decoded.

Removing the query SHALL NOT fail the request, change how the application handles it, or throw to
application code. The SDK SHOULD build the value from request components the framework has already
parsed rather than re-parsing a URL or host with a stricter parser, because a platform URL parser
can reject hosts that the framework serves. If the SDK cannot produce a `$current_url` without the
query, including when such a parse fails, it SHALL omit the property.

This requirement covers only the `$current_url`, `$request_path` and `$pathname` values the
middleware derives. Other request properties an integration sends, such as `$referrer` or a
framework's filtered request parameters, are outside it. A `$current_url` the application passes
explicitly as an event property is sent as given, because explicit event properties win over
context-derived properties. Applications that need specific query parameters add them as their own
properties through the integration's extension point or explicit capture properties.

#### Scenario: the query string is left out of middleware `$current_url`
- **GIVEN** server request context middleware is installed
- **WHEN** a request for `https://app.example.com/orders/42?token=secret&email=a%40example.com` is handled
- **AND** `capture("Backend Work")` is called inside that request
- **THEN** the event property `$current_url` contains no `?` and no `token=secret`
- **AND** `$current_url` ends with `/orders/42`
- **AND** `$request_path`, where the SDK sets it, is `/orders/42`

#### Scenario: an encoded question mark in the path is kept
- **GIVEN** server request context middleware is installed
- **WHEN** a request for `https://app.example.com/files/a%3Fb?x=1` is handled
- **AND** `capture("Backend Work")` is called inside that request
- **THEN** the event property `$current_url` ends with `/files/a%3Fb`
- **AND** `$current_url` does not contain `x=1`

#### Scenario: a host the URL parser rejects does not fail the request
- **GIVEN** server request context middleware is installed
- **AND** the framework accepts the request's host, such as `[1:2]` when any host is allowed
- **WHEN** that request is handled
- **AND** `capture("Backend Work")` is called inside that request
- **THEN** the application handles the request as it would without the middleware
- **AND** the SDK does not throw to application code or capture an exception of its own
- **AND** a captured event either has a `$current_url` without the query or has no `$current_url`

#### Scenario: an explicit `$current_url` is sent as given
- **GIVEN** server request context middleware is installed
- **WHEN** a request for `https://app.example.com/orders/42?token=secret` is handled
- **AND** capture is called inside that request with property `$current_url: https://app.example.com/orders/42?ref=email`
- **THEN** the event property `$current_url` is `https://app.example.com/orders/42?ref=email`
