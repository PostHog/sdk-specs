## MODIFIED Requirements

### Requirement: Payload privacy

Captured strings SHALL NOT carry the credentials and personal data the rules below recognize. Each
redaction replaces what it matched with `[redacted]`, unless a rule names another placeholder. Before
sending, the SDK SHALL:

- redact whole every private key block, before the passes below read the string word by word: the text
  from a `-----BEGIN <label>PRIVATE KEY-----` or `-----BEGIN <label>PRIVATE KEY BLOCK-----` header,
  where `<label>` is at most 40 ASCII uppercase letters, digits, and spaces, through the matching
  `-----END` marker, or through the end of the string when no such marker follows it, because
  truncation cuts a long key off before its footer. A block's markers hold spaces and its body crosses
  raw newlines, so no pass below ever sees one whole: the word-level passes split it at its markers and
  the JSON member pass stops at its first line break. Removing the block first also means the text on
  each side of it is judged on its own, so a credential written against a block
  (`sk-live-123-----BEGIN …`) does not hide in a word too long to scan;
- redact the value of every key that, case-insensitively and as a whole,
  is one of: authorization, cookie, set-cookie, x-api-key, token, password, secret, or api key, api
  token, access token, refresh token, client secret, private key written with `-`, `_`, or no
  separator;
- redact PostHog tokens (`ph` plus a lowercase letter and `_`, then 20 or more of `[A-Za-z0-9_-]`,
  between word boundaries, where only ASCII letters, digits, and `_` are word characters, so a name
  such as `graphs_per_dashboard_and_insight` is kept), URL user info, and URL query and fragment
  fields named by that key list or as a signature (such as `sig`, `signature`, `X-Amz-Signature`);
- redact, inside any string, the value of a JSON member whose key is on that key list, writing
  `"[redacted]"` so JSON stays valid (`"password": "hunter2"` becomes `"password": "[redacted]"`),
  because a tool that returns `structuredContent` also returns it as JSON text. The value is a string,
  number, boolean, or flat array of those; a string may be cut off at a line end or the text's end,
  even after a trailing `\`. Values that nest objects, and JSON inside a JSON string, are out of scope.
  Key blocks are out of this promise: a block that opens inside one JSON string and closes in a later
  one spans the quotes and brackets between them, and taking it whole takes those with it, so a
  captured string that held such a block MAY stop being valid JSON. No credential stays;
- replace with the placeholder `[binary data redacted - not supported by PostHog MCP analytics]` a
  string of 10,240 or more characters that is a `data:` URL whose header ends in `;base64,`, or that,
  once any trailing run of `=` is set aside, is not empty and has first and last 1,024 characters all
  from one alphabet: base64 with `\r` and `\n`, because MIME and PEM base64 break lines, or base64url;
- redact email addresses, IP addresses, Luhn-valid card numbers, US social security numbers, and phone
  numbers from `$mcp_intent` and every property "Property reference" marks sanitized as free text.

The personal data pass SHALL NOT apply to `$mcp_parameters`, `$mcp_response`, `$mcp_error_message`,
`$exception` values, or `$mcp_input_requests` outside each `params.message`. They carry what the
server's own tools received, asked, and returned, data the host already holds, and the SDK relays it as
captured, after the credential passes above. A host that must not send it turns off parameter or
response capture, or edits events in the before-send hook, which is the only way in an SDK that has no
capture options.

Object keys inside `$mcp_parameters`, `$mcp_response`, `$mcp_input_requests`, and
`$mcp_input_responses` are captured strings too, because a result
keyed by data (a link check keyed by signed URL) carries the credential in the key. The key list is
matched against each key as received; the key then SHALL get the PostHog token, URL, JSON member, and
binary passes, with the key limit of "Property reference" in place of the string limit. The SHOULD on
other credential-shaped values below does not extend to keys, because entropy detectors read field names
such as `Get_Organization_Memberships` as credentials. When cutting or redaction makes keys of one object
equal, the SDK SHALL keep the entry whose key as received sorts first by Unicode code point.
The key list SHALL NOT apply to the top-level keys of `$mcp_input_requests` and `$mcp_input_responses`:
they name the server's questions, so a question called `password` does not make its entry a secret. It
applies inside each entry. `$mcp_input_keys` SHALL count a name the PostHog token or URL pass would change as a name that was not
recorded.

These passes SHALL cost in proportion to the property limits, not to the payload. The SDK SHALL first
apply the entry and nesting limits of "Property reference" and the key-based redaction. For each
remaining string with a limit, object keys included, it SHALL run the binary check on the uncut string,
cut the string to its limit plus 1,024 characters, run the remaining passes, then cut it to its limit,
or, when the first cut removed text, also run the same remaining passes on the string's first limit
characters, with no truncation marker, keep the longest common prefix of the two results, compared by
Unicode code point, and cut that to its limit. The margin lets a match that crosses the limit be
recognized whole. A match split by the cut at the limit can be left raw in the second result, but the
first redacts it, and a match no longer than the margin that is split by the cut at the margin lies past
the end of the second result, so the common prefix holds neither. Scanning the whole payload first makes
one large result cost hundreds of milliseconds.

The SDK SHOULD also redact other credential-shaped values (known key formats, long high-entropy
tokens). It SHALL expose a before-send hook that can modify or drop each MCP event after this
requirement and "Event size bounds" apply, whose output is exempt from both, following the
`before-send-hook` capability (a hook that throws drops the event); dropping a `$mcp_tool_call` also
drops its `$exception`.

#### Scenario: Credentials in arguments and error text are redacted
- **GIVEN** an MCP server instrumented by the SDK with a tool "fetch_page" that fails with message "GET https://svc:hunter2@internal.test/doc?token=abc failed"
- **WHEN** an MCP client calls tool "fetch_page" with arguments `{"url": "https://example.com", "api_key": "sk-live-123"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" arguments should have "api_key" equal to "[redacted]"
- **AND** the "$mcp_error_message" should not contain "hunter2"
- **AND** the "$mcp_error_message" should not contain "token=abc"

#### Scenario: A credential in a result's JSON text copy is redacted
- **GIVEN** an MCP server instrumented by the SDK with a tool "get_user" that returns `structuredContent` `{"user":"ada","password":"hunter2"}` and the text block `{"user":"ada","password":"hunter2"}`
- **WHEN** an MCP client calls tool "get_user"
- **AND** the SDK is flushed
- **THEN** the first text block in "$mcp_response" should be `{"user":"ada","password":"[redacted]"}`
- **AND** the "$mcp_response" should not contain "hunter2"

#### Scenario: A private key block in a result is redacted whole
- **GIVEN** an MCP server instrumented by the SDK with a tool "get_deploy_key" that returns the text "use this key:\n-----BEGIN RSA PRIVATE KEY-----\nMIIBOgIBAAJBAKj34\nGkxFhD9SFgkq9Pqw\n-----END RSA PRIVATE KEY-----\nthanks"
- **WHEN** an MCP client calls tool "get_deploy_key"
- **AND** the SDK is flushed
- **THEN** the "$mcp_response" should not contain "MIIBOgIBAAJBAKj34"
- **AND** the "$mcp_response" should not contain "BEGIN RSA PRIVATE KEY"
- **AND** the "$mcp_response" should contain "thanks"

#### Scenario: A key block cut off before its footer is redacted to the end of the string
- **GIVEN** an MCP server instrumented by the SDK with a tool "get_deploy_key" that returns the text "-----BEGIN PGP PRIVATE KEY BLOCK-----\nlQOYBGXk2AEBCADR\nhQIzBF4tZgEQAMc1"
- **WHEN** an MCP client calls tool "get_deploy_key"
- **AND** the SDK is flushed
- **THEN** the "$mcp_response" should not contain "lQOYBGXk2AEBCADR"
- **AND** the "$mcp_response" should not contain "hQIzBF4tZgEQAMc1"

#### Scenario: A credential written against a key block is redacted too
- **GIVEN** an MCP server instrumented by the SDK with a tool "rotate_key"
- **WHEN** an MCP client calls tool "rotate_key" with arguments `{"note": "phc_AbCdEfGhIjKlMnOpQrStUvWx-----BEGIN RSA PRIVATE KEY-----\nMIIBOgIBAAJBAKj34\n-----END RSA PRIVATE KEY-----"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" should not contain "phc_AbCdEfGhIjKlMnOpQrStUvWx"
- **AND** the "$mcp_parameters" should not contain "MIIBOgIBAAJBAKj34"

#### Scenario: A credential in an object key is redacted
- **GIVEN** an MCP server instrumented by the SDK with a tool "check_links"
- **WHEN** an MCP client calls tool "check_links" with arguments `{"links": {"https://bucket.test/a.png?X-Amz-Signature=abc123": "logo"}}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" should not contain "abc123"
- **AND** the "$mcp_parameters" should contain "logo"

#### Scenario: A long signed link used as an object key keeps its start
- **GIVEN** an MCP server instrumented by the SDK with a tool "check_links"
- **WHEN** an MCP client calls tool "check_links" with arguments `{"links": {"<link>": "report"}}`, where `<link>` is "https://acme.s3.amazonaws.com/q3.pdf?token=" followed by 1,300 "A" characters, then "&X-Amz-Signature=abc123"
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" should contain "https://acme.s3.amazonaws.com/q3.pdf"
- **AND** the "$mcp_parameters" should not contain "AAAAAAAAAAAAAAAAAAAA"
- **AND** the "$mcp_parameters" should contain "report"

#### Scenario: A PostHog token is redacted only as a whole word
- **GIVEN** an MCP server instrumented by the SDK with a tool "save_note"
- **WHEN** an MCP client calls tool "save_note" with arguments `{"note": "key phc_AbCdEfGhIjKlMnOpQrStUvWx for graphs_per_dashboard_and_insight"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" should not contain "phc_AbCdEfGhIjKlMnOpQrStUvWx"
- **AND** the "$mcp_parameters" should contain "graphs_per_dashboard_and_insight"

#### Scenario: Line-wrapped base64 in a result is replaced
- **GIVEN** an MCP server instrumented by the SDK with a tool "export" that returns a text block of 157 lines of 76 base64 characters joined by `\r\n`, the last line ending in "=="
- **WHEN** an MCP client calls tool "export"
- **AND** the SDK is flushed
- **THEN** the first text block in "$mcp_response" should be "[binary data redacted - not supported by PostHog MCP analytics]"

#### Scenario: Personal data in tool payloads is relayed as captured
- **GIVEN** an MCP server instrumented by the SDK with a tool "lookup_customer" that returns the text "Customer ada@example.com"
- **WHEN** an MCP client calls tool "lookup_customer" with arguments `{"email": "ada@example.com", "context": "look up ada@example.com"}`
- **AND** the SDK is flushed
- **THEN** the "$mcp_parameters" should contain "ada@example.com"
- **AND** the "$mcp_response" should contain "ada@example.com"
- **AND** the "$mcp_intent" should not contain "ada@example.com"
