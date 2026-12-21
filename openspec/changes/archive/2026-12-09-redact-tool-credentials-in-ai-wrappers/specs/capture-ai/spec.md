## ADDED Requirements

### Requirement: AI wrappers redact tool credentials

PostHog's AI wrapper libraries and the OpenTelemetry AI bridge SHALL replace the credentials in the tool definitions they capture as `$ai_tools` with the string `"[REDACTED]"`.
The requirement binds any SDK that ships provider wrappers or an OpenTelemetry AI bridge that captures tool definitions, today posthog-python, posthog-js (`@posthog/ai`), posthog-dotnet (`PostHog.AI`) and posthog-elixir (the Req integration), whether or not that SDK exposes `capture_ai`. An SDK without either is conformant.

Key names are compared after lowercasing and removing `-`, `_` and whitespace, so `api_key`, `apiKey` and `API-Key` are the same key. This applies to the credential keys, to the Gemini fields that mark a Gemini tool, and to `functionDeclarations`.

- A tool entry whose `type` is `"mcp"` or `"mcp_server"` SHALL have its `headers` and `authorization` values replaced.
- A Vercel AI SDK provider tool, an entry whose `type` is `"provider"` or `"provider-defined"` and whose `id` is `"openai.mcp"`, `"xai.mcp"` or `"google.mcp_server"`, SHALL have the `headers` and `authorization` values inside its `args` replaced.
- A Gemini tool, an entry with any of the fields `codeExecution`, `computerUse`, `enterpriseWebSearch`, `exaAiSearch`, `fileSearch`, `googleMaps`, `googleSearch`, `googleSearchRetrieval`, `mcpServers`, `parallelAiSearch`, `retrieval` or `urlContext`, SHALL have every `apiKey`, `apiAuth`, `authConfig` and `headers` value inside it replaced, at any depth, except under `functionDeclarations`.
- A tool entry encoded as a JSON string, as OpenTelemetry attributes carry them, SHALL be decoded before these rules apply. An entry that cannot be decoded is an entry the wrapper cannot read.
- A credential field that is absent or null SHALL NOT be replaced, and the wrapper SHALL NOT add a `"[REDACTED]"` field. **AI capture drops null-valued object properties** still applies to the captured entry.
- Every other field and every other tool entry SHALL be captured unchanged. Function declarations and parameter schemas SHALL NOT be altered, even when a parameter is named `authorization`, `headers` or `apiKey`.
- Redaction SHALL apply whether privacy mode is on or off, and whatever `enable_full_ai_capture` is set to.
- Redaction SHALL NOT alter the request sent to the provider, and SHALL NOT alter payloads passed to `capture_ai` directly.
- Redaction SHALL NOT raise into the instrumented call. An entry the wrapper cannot read SHALL be captured without its credentials, for example as a stub that keeps only its `type`.

#### Scenario: MCP tool credentials are redacted (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include `{"type": "mcp", "server_label": "deploys", "headers": {"Authorization": "Bearer <token>"}, "authorization": "<token>"}`
- **WHEN** the generation is captured
- **THEN** `$ai_tools` should hold that entry with `headers` and `authorization` set to `"[REDACTED]"`
- **AND** `type` and `server_label` should be unchanged

#### Scenario: absent or null credential fields are not replaced (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include `{"type": "mcp", "server_label": "docs", "authorization": null}`
- **WHEN** the generation is captured
- **THEN** `$ai_tools` should hold that entry with its `type` and `server_label` unchanged
- **AND** no field of that entry should be `"[REDACTED]"`

#### Scenario: function schemas are never altered (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include a function tool with parameters named `authorization`, `headers` and `apiKey`
- **WHEN** the generation is captured
- **THEN** `$ai_tools` should hold that function tool unchanged

#### Scenario: Vercel AI SDK provider MCP tool credentials are redacted (@server)
- **GIVEN** the OpenTelemetry AI bridge exporting a span whose tool definitions include `{"type": "provider", "id": "openai.mcp", "args": {"serverUrl": "https://mcp.example.com", "headers": {"Authorization": "Bearer <token>"}}}`, once as an object and once as a JSON string
- **WHEN** the AI event is captured
- **THEN** `$ai_tools` should hold both entries with `args.headers` set to `"[REDACTED]"`
- **AND** `args.serverUrl` should be unchanged

#### Scenario: Gemini tool credentials are redacted and function declarations kept (@server)
- **GIVEN** a Gemini wrapper capturing a request whose tools include `{"retrieval": {"externalApi": {"endpoint": "https://search.example.com", "apiAuth": {"apiKeyConfig": {"apiKeyString": "<key>"}}}}}` and `{"functionDeclarations": [<a declaration with an apiKey parameter>], "googleSearch": {}}`
- **WHEN** the generation is captured
- **THEN** the retrieval entry's `apiAuth` should be `"[REDACTED]"` and its `endpoint` unchanged
- **AND** the entry with `functionDeclarations` should be unchanged

#### Scenario: other spellings and the mcp_server type are covered (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include `{"type": "mcp_server", "name": "deploys", "headers": {"Authorization": "Bearer <token>"}}`, `{"google_maps": {"auth_config": {"api_key": "<key>"}}}` and `{"function_declarations": [<a declaration with an api_key parameter>], "google_search": {}}`
- **WHEN** the generation is captured
- **THEN** the `mcp_server` entry's `headers` should be `"[REDACTED]"`
- **AND** the `google_maps` entry's `auth_config` should be `"[REDACTED]"`
- **AND** the entry with `function_declarations` should be unchanged

#### Scenario: redaction ignores the full AI capture flag (@server)
- **GIVEN** a client with `enable_full_ai_capture` set to true
- **AND** an AI wrapper capturing a request whose tools include an MCP tool with `authorization`
- **WHEN** the generation is captured
- **THEN** that entry's `authorization` in `$ai_tools` should be `"[REDACTED]"`

#### Scenario: an entry the wrapper cannot read keeps no credentials (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include an MCP entry the wrapper cannot read or copy, holding `authorization`
- **WHEN** the generation is captured
- **THEN** the instrumented call should succeed
- **AND** `$ai_tools` should hold no credential value from that entry

#### Scenario: the provider request is unchanged (@server)
- **GIVEN** an AI wrapper capturing a request whose tools include an MCP tool with credentials
- **WHEN** the request is sent and the generation is captured
- **THEN** the request the provider receives should hold the original credentials
- **AND** only the captured `$ai_tools` should hold `"[REDACTED]"`

#### Scenario: capture_ai payloads are not redacted (@server)
- **GIVEN** the SDK is initialized
- **WHEN** `capture_ai` is called directly with `$ai_tools` holding `{"type": "mcp", "server_label": "deploys", "authorization": "<token>"}`
- **AND** the SDK is flushed
- **THEN** the AI batch endpoint should receive that entry with `authorization` unchanged
