@public @canonical_behavior @acceptance @mcp-analytics
Feature: MCP analytics
  Acceptance tests for the canonical MCP analytics behavior across PostHog server SDKs.
  The SDK adapter hosts a small MCP server instrumented by the SDK and acts as its MCP client.
  Unless a scenario says otherwise, the adapter's MCP transport carries no session.
  Scenarios tagged @mcp_input_required_capable, @mcp_task_created_capable, @mcp_unknown_tool_capable, @mcp_tools_list_capable, @mcp_task_store_capable,
  or tagged @mcp_missing_capability_capable, @mcp_feedback_capable, @mcp_host_properties_capable, or @mcp_event_properties_capable cover optional behavior;
  they apply only to an SDK that declares the matching capability.

  Background:
    Given an isolated SDK instance
    And the mock PostHog server is reset
    And the SDK is initialized with token "test-token" and flush threshold 20

  @server
  Scenario: A successful tool call produces one event with the required properties
    Given an instrumented MCP server with a tool "search_docs" that returns the text "Found 3 results"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then exactly 1 received event should be named "$mcp_tool_call"
    And the "$mcp_tool_call" event property "$mcp_tool_name" should equal "search_docs"
    And the "$mcp_tool_call" event property "$mcp_is_error" should equal JSON false
    And the "$mcp_tool_call" event property "$mcp_duration_ms" should be a number
    And the "$mcp_tool_call" event property "$mcp_source" should equal "posthog_mcp_analytics"
    And the "$mcp_tool_call" event property "$session_id" should be a non-empty string

  @server
  Scenario: A tool result reaches the client unchanged
    Given an instrumented MCP server with conversation anchoring disabled and a tool "search_docs" that returns the text "Found 3 results"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client should receive a result with exactly one text block "Found 3 results" and isError false

  @server
  Scenario: An unreachable PostHog endpoint does not affect the tool call
    Given an instrumented MCP server with a tool "search_docs" that returns the text "Found 3 results"
    And the mock PostHog server rejects all requests
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the MCP client should receive a result that includes the text block "Found 3 results"

  @server
  Scenario: A result that asks for more input is counted once, when the call completes
    Given an instrumented MCP server with a tool "deploy" that first returns a result with resultType "input_required" carrying one "elicitation/create" request
    When the MCP client calls tool "deploy" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then no received event should be named "$mcp_tool_call"
    When the MCP client retries the call to "deploy" with the requested input
    And pending captures are flushed
    Then exactly 1 received event should be named "$mcp_tool_call"

  @server @mcp_input_required_capable
  Scenario: A round that asks for more input is recorded
    Given an instrumented MCP server with a tool "deploy" that first returns a result with resultType "input_required" carrying one "elicitation/create" request
    When the MCP client calls tool "deploy" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then exactly 1 received event should be named "$mcp_input_required"
    And the "$mcp_input_required" event property "$mcp_tool_name" should equal "deploy"
    And the "$mcp_input_required" event property "$mcp_input_request_methods" should equal JSON ["elicitation/create"]
    And the "$mcp_input_required" event property "$mcp_duration_ms" should be a number

  @server @mcp_input_required_capable
  Scenario: A round records what it asks for, and the retry records what the user chose
    Given an instrumented MCP server with a tool "send_invoice" that first returns a result with resultType "input_required" and requestState "opaque-state", carrying one "elicitation/create" request under key "confirm" in form mode with message "Send the invoice to ada@example.com?"
    When the MCP client calls tool "send_invoice" with JSON arguments:
      """application/json
      {}
      """
    And the MCP client retries the call to "send_invoice" with requestState "opaque-state" and JSON input responses:
      """application/json
      {"confirm":{"action":"accept","content":{"note":"Ada Lovelace, 12 Baker Street"}}}
      """
    And pending captures are flushed
    Then the "$mcp_input_required" event property "$mcp_input_requests" should include JSON {"confirm":{"method":"elicitation/create","params":{"mode":"form"}}}
    And the "$mcp_input_required" event property "$mcp_input_requests" should not contain "ada@example.com"
    And the "$mcp_tool_call" event property "$mcp_input_responses" should equal JSON {"confirm":{"action":"accept"}}
    And no received event should contain "opaque-state"
    And no received event should contain "Baker Street"

  @server @mcp_input_required_capable
  Scenario: A tool that asks twice records the first choice on the second round
    Given an instrumented MCP server with a tool "delete_project" that asks for input under key "confirm", then under key "type_name", then returns the text "deleted"
    When the MCP client calls tool "delete_project" with JSON arguments:
      """application/json
      {}
      """
    And the MCP client accepts each input request until the call completes
    And pending captures are flushed
    Then exactly 2 received events should be named "$mcp_input_required"
    And the first "$mcp_input_required" event should not have property "$mcp_input_responses"
    And the second "$mcp_input_required" event property "$mcp_input_responses" should equal JSON {"confirm":{"action":"accept"}}
    And the "$mcp_tool_call" event property "$mcp_input_responses" should equal JSON {"type_name":{"action":"accept"}}

  @server @mcp_input_required_capable
  Scenario: With response capture off, a round keeps only what kind of input it asks for
    Given an instrumented MCP server with response capture disabled and a tool "connect" that first returns a result with resultType "input_required" carrying one "elicitation/create" request under key "auth" in url mode with message "Connect your account", and url "https://auth.example.com/start"
    When the MCP client calls tool "connect" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_input_required" event property "$mcp_input_requests" should equal JSON {"auth":{"method":"elicitation/create","params":{"mode":"url"}}}

  @server @mcp_input_required_capable
  Scenario: A form's pre-filled value is not recorded
    Given an instrumented MCP server with a tool "send_invoice" that first returns a result with resultType "input_required" carrying one "elicitation/create" request under key "confirm" in form mode whose requested schema has a string property "recipient" with default "Ada Lovelace"
    When the MCP client calls tool "send_invoice" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_input_required" event property "$mcp_input_requests" should contain "recipient"
    And the "$mcp_input_required" event property "$mcp_input_requests" should not contain "Ada Lovelace"

  @server @mcp_input_required_capable
  Scenario: A question named like a secret still records the choice
    Given an instrumented MCP server with a tool "sign_in" that first returns a result with resultType "input_required" and requestState "opaque-state", carrying one "elicitation/create" request under key "password" in form mode with message "Confirm your sign-in"
    When the MCP client calls tool "sign_in" with JSON arguments:
      """application/json
      {}
      """
    And the MCP client retries the call to "sign_in" with requestState "opaque-state" and JSON input responses:
      """application/json
      {"password":{"action":"accept","content":{"password":"hunter2"}}}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_input_responses" should equal JSON {"password":{"action":"accept"}}
    And no received event should contain "hunter2"

  @server @mcp_input_required_capable
  Scenario: A request that is not an elicitation keeps only its method
    Given an instrumented MCP server with a tool "summarize" that first returns a result with resultType "input_required" carrying one "sampling/createMessage" request under key "draft" with systemPrompt "Reply to Ada Lovelace"
    When the MCP client calls tool "summarize" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_input_required" event property "$mcp_input_requests" should equal JSON {"draft":{"method":"sampling/createMessage"}}
    And no received event should contain "Ada Lovelace"

  @server
  Scenario: A task handle is never counted as a successful call
    Given an instrumented MCP server with a tool "export_report" that returns a task and completes it later
    When the MCP client calls tool "export_report" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then no received event should be named "$mcp_tool_call"

  @server @mcp_task_created_capable
  Scenario: A task handle emits $mcp_task_created without its taskId
    Given an instrumented MCP server with a tool "export_report" that returns a task and completes it later
    When the MCP client calls tool "export_report" with JSON arguments:
      """application/json
      {"format":"csv"}
      """
    And pending captures are flushed
    Then no received event should be named "$mcp_tool_call"
    And exactly 1 received event should be named "$mcp_task_created"
    And the "$mcp_task_created" event property "$mcp_tool_name" should equal "export_report"
    And the "$mcp_task_created" event property "$mcp_duration_ms" should be a number

  @server @mcp_task_store_capable
  Scenario: A task-backed call is counted once, when the task finishes
    Given an instrumented MCP server with a tool "export_report" that returns a task and completes it later
    When the MCP client calls tool "export_report" with JSON arguments:
      """application/json
      {}
      """
    And the task for "export_report" reaches status "completed"
    And pending captures are flushed
    Then exactly 1 received event should be named "$mcp_tool_call"
    And the "$mcp_tool_call" event property "$mcp_is_error" should equal JSON false
    And the "$mcp_tool_call" event property "$mcp_is_task" should equal JSON true

  @server
  Scenario: Tool metadata from the server's tools is attached to calls, without a prior listing
    Given an instrumented MCP server with a tool "search_docs" described as "Search the docs" with _meta category "docs"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_tool_description" should equal "Search the docs"
    And the "$mcp_tool_call" event property "$mcp_tool_category" should equal "docs"

  @server @case:acceptance:server:mcp-analytics:failure:<case_id>
  Scenario Outline: A failed tool call is captured as an error
    Given an instrumented MCP server with a tool "fetch_page" that <failure>
    When the MCP client calls tool "fetch_page" with JSON arguments:
      """application/json
      {"url":"https://example.com"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_is_error" should equal JSON true
    And the "$mcp_tool_call" event property "$mcp_error_message" should equal "<message>"
    And the "$mcp_tool_call" event property "$mcp_error_type" should be a non-empty string

    Examples:
      | case_id      | failure                                                         | message            |
      | is_error     | returns a result with isError true and the text "403 Forbidden" | 403 Forbidden      |
      | thrown_error | throws an error with message "upstream timed out"               | upstream timed out |

  @server
  Scenario: A thrown error's type names the failure
    Given an instrumented MCP server with a tool "query" whose handler throws an error of a custom type named "UpstreamTimeout" with message "upstream timed out"
    When the MCP client calls tool "query" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_error_type" should name the type "UpstreamTimeout"
    And exactly 1 received event should be named "$exception"
    And the "$exception" event's first exception type should name the type "UpstreamTimeout"
    And the "$exception" event property "$exception_level" should equal "error"
    And the "$exception" event property "$mcp_tool_name" should equal "query"
    And the "$exception" event property "$session_id" should equal the "$mcp_tool_call" event property "$session_id"

  @server
  Scenario: An explicit error type labels the call but not the exception
    Given the SDK's manual MCP capture API records a failed call to tool "query" with error type "validation" and a thrown error of a custom type named "UpstreamTimeout"
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_error_type" should equal "validation"
    And the "$exception" event's first exception type should name the type "UpstreamTimeout"

  @server
  Scenario: The error classifier labels an isError result as an expected failure
    Given an instrumented MCP server with conversation anchoring disabled, an error classifier that returns error type "not_found" and expected true, and a tool "get_record" that returns a result with isError true and the text "record not found"
    When the MCP client calls tool "get_record" with JSON arguments:
      """application/json
      {"id":"rec_1"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_is_error" should equal JSON true
    And the "$mcp_tool_call" event property "$mcp_error_type" should equal "not_found"
    And the "$mcp_tool_call" event property "$mcp_error_expected" should equal JSON true
    And the "$mcp_tool_call" event property "$mcp_error_message" should equal "record not found"
    And the MCP client should receive a result with exactly one text block "record not found" and isError true

  @server
  Scenario: A failed call without a classification has no expected flag
    Given an instrumented MCP server with a tool "get_record" that returns a result with isError true and the text "record not found"
    When the MCP client calls tool "get_record" with JSON arguments:
      """application/json
      {"id":"rec_1"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_is_error" should equal JSON true
    And the "$mcp_tool_call" event should not have property "$mcp_error_expected"

  @server
  Scenario: A manually captured failure can be marked expected
    Given the SDK's manual MCP capture API records a failed call to tool "query" with error type "rate_limited" and expected true
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_is_error" should equal JSON true
    And the "$mcp_tool_call" event property "$mcp_error_type" should equal "rate_limited"
    And the "$mcp_tool_call" event property "$mcp_error_expected" should equal JSON true

  @server
  Scenario: A call to a tool that does not exist is not counted as a call
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "no_such_tool" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then no received event should be named "$mcp_tool_call"

  @server @mcp_unknown_tool_capable
  Scenario: A call to a tool that does not exist is recorded as unknown
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "no_such_tool" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then exactly 1 received event should be named "$mcp_unknown_tool"
    And the "$mcp_unknown_tool" event property "$mcp_tool_name" should equal "no_such_tool"

  @server
  Scenario: The context argument is advertised, captured as intent, and removed
    Given an instrumented MCP server with a tool "search_docs" whose schema declares only "query"
    When the MCP client lists tools
    Then the advertised schema for tool "search_docs" should declare a string property "context"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags","context":"find the flags docs"}
      """
    And pending captures are flushed
    Then the tool handler for "search_docs" should have received JSON arguments {"query":"flags"}
    And the "$mcp_tool_call" event property "$mcp_intent" should equal "find the flags docs"
    And the "$mcp_tool_call" event property "$mcp_intent_source" should equal "context_parameter"

  @server @mcp_fresh_lowlevel_ownership_capable
  Scenario: A fresh low-level server resolves injected argument ownership
    Given automatic instrumentation creates a fresh low-level server for "tools/call"
    And the tool "search_docs" has a strict schema that declares only "query"
    And that server instance has not served "tools/list"
    And a host callback resolves tool "search_docs" to its original schema before SDK injection
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags","context":"find docs","llm_model":"model-a"}
      """
    And pending captures are flushed
    Then the tool handler for "search_docs" should have received JSON arguments {"query":"flags"}
    And the "$mcp_tool_call" event property "$mcp_intent" should equal "find docs"
    And the "$mcp_tool_call" event property "$mcp_llm_model" should equal "model-a"

  @server
  Scenario: A tool that declares its own context keeps it as data, not intent
    Given an instrumented MCP server with a tool "summarize" whose schema declares a string property "context"
    When the MCP client calls tool "summarize" with JSON arguments:
      """application/json
      {"context":"the meeting notes"}
      """
    And pending captures are flushed
    Then the tool handler for "summarize" should have received JSON arguments {"context":"the meeting notes"}
    And the "$mcp_tool_call" event should not have property "$mcp_intent"
    And the "$mcp_tool_call" event property "$mcp_parameters" should include JSON {"request":{"params":{"arguments":{"context":"the meeting notes"}}}}

  @server
  Scenario: Personal data in the intent is redacted
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"orders","context":"find orders for alice@example.com"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_intent" should equal "find orders for [redacted]"

  @server
  Scenario: Clients without a session or handle never share a session
    Given an instrumented MCP server with conversation anchoring disabled and a tool "search_docs" that returns the text "ok"
    When MCP client "A" calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And MCP client "B" calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then exactly 2 received events should be named "$mcp_tool_call"
    And the two "$mcp_tool_call" events should have different "$session_id" values

  @server
  Scenario: A conversation handle keeps a stateless client's calls in one session
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should end with a conversation_id text block
    When the MCP client calls tool "search_docs" again with the returned conversation_id
    And pending captures are flushed
    Then exactly 2 received events should be named "$mcp_tool_call"
    And both "$mcp_tool_call" events should have the same "$session_id"
    And both "$mcp_tool_call" events should have property "$mcp_conversation_id" equal to the returned conversation_id

  @server
  Scenario: A malformed conversation handle is replaced and never reaches the tool
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags","conversation_id":"not-a-uuid"}
      """
    Then the MCP client result should end with a conversation_id text block
    And the tool handler for "search_docs" should have received JSON arguments {"query":"flags"}

  @server
  Scenario: A conversation handle derives the canonical session id
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags","conversation_id":"0190f0e8-7a6b-7c3d-9e4f-5a6b7c8d9e0f"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$session_id" should equal "ses_6df45f0102a182bcd5e8dd5dad6c65a0"

  @server
  Scenario: A single JSON-object result carries the handle as a key
    Given an instrumented MCP server with a tool "get_record" that returns the text:
      """application/json
      {"id":12345678901234567890,"status":"open"}
      """
    When the MCP client calls tool "get_record" with JSON arguments:
      """application/json
      {}
      """
    Then the MCP client result should have exactly one text block
    And the MCP client result's text should be a JSON object with property "status" equal to "open" and a conversation_id
    And the MCP client result's text, parsed without losing precision, should have property "id" equal to the integer 12345678901234567890
    When the MCP client calls tool "get_record" again with the returned conversation_id
    And pending captures are flushed
    Then the MCP client should receive a result with exactly one text block and isError false, whose text is:
      """application/json
      {"id":12345678901234567890,"status":"open"}
      """
    And exactly 2 received events should be named "$mcp_tool_call"
    And both "$mcp_tool_call" events should have the same "$session_id"
    And both "$mcp_tool_call" events should have property "$mcp_conversation_id" equal to the returned conversation_id

  @server
  Scenario: A result object with its own conversation_id keeps it and gets a separate block
    Given an instrumented MCP server with a tool "get_ticket" that returns the text:
      """application/json
      {"conversation_id":"crm-42"}
      """
    When the MCP client calls tool "get_ticket" with JSON arguments:
      """application/json
      {}
      """
    Then the MCP client result's first text block should be:
      """application/json
      {"conversation_id":"crm-42"}
      """
    And the MCP client result should end with a conversation_id text block

  @server
  Scenario: A result with several content blocks gets a separate block even when the first holds a JSON object
    Given an instrumented MCP server with a tool "get_report" that returns these text blocks:
      | text        |
      | {"count":3} |
      | done        |
    When the MCP client calls tool "get_report" with JSON arguments:
      """application/json
      {}
      """
    Then the MCP client result should have exactly 3 content blocks
    And the MCP client result's first text block should be:
      """application/json
      {"count":3}
      """
    And the MCP client result should end with a conversation_id text block

  @server
  Scenario: A result that is not one JSON-object text block gets a separate block
    Given an instrumented MCP server with a tool "list_ids" that returns the text "[1,2]"
    When the MCP client calls tool "list_ids" with JSON arguments:
      """application/json
      {}
      """
    Then the MCP client result's first text block should be "[1,2]"
    And the MCP client result should end with a conversation_id text block

  @server
  Scenario: A client conversation id sets the session and adds no conversation_id block
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with _meta {"openai/session":"v1/conv-example-0001"} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should not contain a conversation_id text block
    When pending captures are flushed
    Then the "$mcp_tool_call" event property "$session_id" should equal "ses_2f5d35b7108d17c807766f2f769a1e8c"
    And the "$mcp_tool_call" event should not have property "$mcp_conversation_id"
    And the "$mcp_tool_call" event property "$mcp_session_source" should equal "client_metadata"

  @server
  Scenario: A client conversation id wins over a conversation handle
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with _meta {"openai/session":"v1/conv-example-0001"} and JSON arguments:
      """application/json
      {"query":"flags","conversation_id":"0190f0e8-7a6b-7c3d-9e4f-5a6b7c8d9e0f"}
      """
    And pending captures are flushed
    Then the tool handler for "search_docs" should have received JSON arguments {"query":"flags"}
    And the "$mcp_tool_call" event property "$session_id" should equal "ses_2f5d35b7108d17c807766f2f769a1e8c"
    And the "$mcp_tool_call" event should not have property "$mcp_conversation_id"

  @server
  Scenario: A client conversation id sets the session with conversation anchoring disabled
    Given an instrumented MCP server with conversation anchoring disabled and a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with _meta {"openai/session":"v1/conv-example-0001"} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$session_id" should equal "ses_2f5d35b7108d17c807766f2f769a1e8c"

  @server
  Scenario: An invalid client conversation id falls back to a handle
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "codex-mcp-client/0.50.0" calls tool "search_docs" with _meta {"sessionId":"not-a-uuid"} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should end with a conversation_id text block

  @server
  Scenario: An invalid id from a handle-free client gets no handle
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with _meta {"openai/session":""} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should not contain a conversation_id text block
    When the MCP client with User-Agent "openai-mcp/1.0.0 (ChatGPT)" calls tool "search_docs" with _meta {"openai/session":""} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should not contain a conversation_id text block
    When pending captures are flushed
    Then exactly 2 received events should be named "$mcp_tool_call"
    And the two "$mcp_tool_call" events should have different "$session_id" values

  @server
  Scenario: A Codex session id sets the session
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "codex-mcp-client/0.50.0" calls tool "search_docs" with _meta {"sessionId":"019A4F2E-1C3D-7B8A-9E0F-1A2B3C4D5E6F"} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should not contain a conversation_id text block
    When pending captures are flushed
    Then the "$mcp_tool_call" event property "$session_id" should equal "ses_0fdf126b8e2c1f9689ca12f3dd3383e6"

  @server
  Scenario: A VS Code conversation id sets the session for a client named in _meta
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client on protocol revision "2026-07-28" with clientInfo name "Visual Studio Code" version "1.105.0" calls tool "search_docs" with _meta {"vscode.conversationId":"3f1c2b7e-8d4a-4c6b-9a1e-5f2d7c8b9a0e"} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should not contain a conversation_id text block
    When pending captures are flushed
    Then the "$mcp_tool_call" event property "$session_id" should equal "ses_0571acb894e6753d33e37e5c2b327c59"

  @server
  Scenario Outline: Other OpenAI, Claude, and Cursor ids set the session
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "<user_agent>" calls tool "search_docs" with _meta <meta> and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should not contain a conversation_id text block
    When pending captures are flushed
    Then the "$mcp_tool_call" event property "$session_id" should equal "<session_id>"
    And the "$mcp_tool_call" event property "$mcp_session_source" should equal "client_metadata"

    Examples:
      | user_agent               | meta                                              | session_id                           |
      | openai-mcp/1.0.0         | {"openai/session":"v1/conv-example-0002"}         | ses_2f5d376a108d1c81981437baef65d7fd |
      | openai-mcp/1.0.0 (Codex) | {"openai/session":"v1/conv-example-0002"}         | ses_2f5d376a108d1c81981437baef65d7fd |
      | Claude-User              | {"com.anthropic/session":"conv-example-0003"}     | ses_c17a08a8c1b6d9f73938338cab87f78f |
      | claude-code/2.0.0        | {"com.anthropic/session":"conv-example-0003"}     | ses_c17a08a8c1b6d9f73938338cab87f78f |
      | Cursor/2.0.0             | {"gen_ai.conversation.id":"conv-example-0004"}    | ses_881d659a466ca5f7ff38c86ae42f638f |
      | Claude-User              | {"com.anthropic/session":"xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"} | ses_fb723fab90ff245e513b2b33fb55249e |

  @server
  Scenario Outline: A Claude or Cursor client named in _meta is recognized
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client on protocol revision "2026-07-28" with clientInfo name "<client_name>" version "1.0.0" calls tool "search_docs" with _meta <meta> and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should not contain a conversation_id text block
    When pending captures are flushed
    Then the "$mcp_tool_call" event property "$session_id" should equal "<session_id>"

    Examples:
      | client_name        | meta                                           | session_id                           |
      | Anthropic/ClaudeAI | {"com.anthropic/session":"conv-example-0003"}  | ses_c17a08a8c1b6d9f73938338cab87f78f |
      | claude-code        | {"com.anthropic/session":"conv-example-0003"}  | ses_c17a08a8c1b6d9f73938338cab87f78f |
      | Cursor             | {"gen_ai.conversation.id":"conv-example-0004"} | ses_881d659a466ca5f7ff38c86ae42f638f |
      | cursor-vscode      | {"gen_ai.conversation.id":"conv-example-0004"} | ses_881d659a466ca5f7ff38c86ae42f638f |

  @server
  Scenario Outline: Raycast ids set the session
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "<user_agent>" calls tool "search_docs" with _meta <meta> and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should not contain a conversation_id text block
    When pending captures are flushed
    Then the "$mcp_tool_call" event property "$session_id" should equal "ses_cc730e235aa9d258aa9b211b9fba615c"
    And the "$mcp_tool_call" event property "$mcp_session_source" should equal "client_metadata"

    Examples:
      | user_agent          | meta                                                              |
      | Raycast/1.0.0       | {"gen_ai.conversation.id":"5f0c24ec-5a9f-86ae-862f-a79354952bc0"} |
      | RaycastAgents/1.0.0 | {"gen_ai.conversation.id":"5f0c24ec-5a9f-86ae-862f-a79354952bc0"} |
      | RaycastAgents/1.0.0 | {"gen_ai.conversation.id":"5F0C24EC-5A9F-86AE-862F-A79354952BC0"} |

  @server
  Scenario Outline: A Raycast client named in _meta is recognized
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client on protocol revision "2026-07-28" with clientInfo name "<client_name>" version "1.0.0" calls tool "search_docs" with _meta <meta> and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should not contain a conversation_id text block
    When pending captures are flushed
    Then the "$mcp_tool_call" event property "$session_id" should equal "ses_cc730e235aa9d258aa9b211b9fba615c"

    Examples:
      | client_name    | meta                                                              |
      | raycast        | {"gen_ai.conversation.id":"5f0c24ec-5a9f-86ae-862f-a79354952bc0"} |
      | Raycast Agents | {"gen_ai.conversation.id":"5f0c24ec-5a9f-86ae-862f-a79354952bc0"} |

  @server
  Scenario Outline: An invalid or foreign Raycast id gets a handle
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "<user_agent>" calls tool "search_docs" with _meta <meta> and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should end with a conversation_id text block
    When pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_session_source" should equal "conversation"

    Examples:
      | user_agent          | meta |
      | Raycast/1.0.0       | {"gen_ai.conversation.id":"conv-example-0004"} |
      | Raycast/1.0.0       | {"gen_ai.conversation.id":"00000000-0000-0000-0000-000000000000"} |
      | RaycastAgents/1.0.0 | {"gen_ai.conversation.id":""} |
      | RaycastAgents/1.0.0 | {"gen_ai.conversation.id":42} |
      | RaycastAgents/1.0.0 | {"vscode.conversationId":"3f1c2b7e-8d4a-4c6b-9a1e-5f2d7c8b9a0e"} |

  @server
  Scenario Outline: An invalid or foreign printable id gets a handle
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "<user_agent>" calls tool "search_docs" with _meta <meta> and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should end with a conversation_id text block
    When pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_session_source" should equal "conversation"

    Examples:
      | user_agent   | meta |
      | Claude-User  | {"com.anthropic/session":""} |
      | Claude-User  | {"com.anthropic/session":"xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"} |
      | Claude-User  | {"com.anthropic/session":"conv-\u00e9xample"} |
      | Claude-User  | {"com.anthropic/session":42} |
      | Cursor/2.0.0 | {"com.anthropic/session":"conv-example-0003"} |
      | Claude-User  | {"gen_ai.conversation.id":"conv-example-0004"} |

  @server
  Scenario: A key is read only from the client that defines it
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "example-client/1.0" calls tool "search_docs" with _meta {"sessionId":"019a4f2e-1c3d-7b8a-9e0f-1a2b3c4d5e6f","openai/session":"v1/conv-example-0001"} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result should end with a conversation_id text block
    When pending captures are flushed
    Then the "$mcp_tool_call" event property "$session_id" should not equal "ses_0fdf126b8e2c1f9689ca12f3dd3383e6"
    And the "$mcp_tool_call" event property "$session_id" should not equal "ses_2f5d35b7108d17c807766f2f769a1e8c"
    And the "$mcp_tool_call" event property "$mcp_session_source" should equal "conversation"

  @server
  Scenario Outline: Only a handle-free client's call goes without a conversation_id block
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client with User-Agent "<user_agent>" calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    Then the MCP client result <outcome>

    Examples:
      | user_agent                             | outcome                                         |
      | openai-mcp/1.0.0 (ChatGPT)             | should not contain a conversation_id text block |
      | openai-mcp/1.0.0 ( chatgpt; web)       | should not contain a conversation_id text block |
      | openai-mcp/1.0.0 (Codex)               | should end with a conversation_id text block    |
      | openai-mcp/1.0.0 (ChatGPT-Agent)       | should end with a conversation_id text block    |
      | Mozilla/5.0 openai-mcp/1.0.0 (ChatGPT) | should end with a conversation_id text block    |
      | codex-mcp-client/0.50.0                | should end with a conversation_id text block    |
      | openai-mcp/1.0.0                       | should end with a conversation_id text block    |
      | Claude-User                            | should end with a conversation_id text block    |
      | claude-code/2.0.0                      | should end with a conversation_id text block    |
      | Cursor/2.0.0                           | should end with a conversation_id text block    |
      | Raycast/1.0.0                          | should end with a conversation_id text block    |
      | RaycastAgents/1.0.0                    | should end with a conversation_id text block    |

  @server
  Scenario: Only a handle-free client's listing has no conversation_id argument
    Given an instrumented MCP server with a tool "search_docs" whose schema declares only "query"
    When the MCP client with User-Agent "openai-mcp/1.0.0 (ChatGPT)" lists tools
    Then the advertised schema for tool "search_docs" should declare a string property "context"
    And the advertised schema for tool "search_docs" should not declare a property "conversation_id"
    When the MCP client with User-Agent "example-client/1.0" lists tools
    Then the advertised schema for tool "search_docs" should declare a property "conversation_id"
    When the MCP client with User-Agent "codex-mcp-client/0.50.0" lists tools
    Then the advertised schema for tool "search_docs" should declare a property "conversation_id"

  @server
  Scenario: An anonymous call does not create a person
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event's distinct_id should equal its property "$session_id"
    And the "$mcp_tool_call" event option "process_person_profile" should equal JSON false
    And the "$mcp_tool_call" event property "$process_person_profile" should be absent

  @server
  Scenario: An identified call processes the person
    Given an instrumented MCP server whose identify callback returns distinct id "user-123" with properties {"plan":"pro"}
    And the instrumented MCP server has a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event field "distinct_id" should equal "user-123"
    And the "$mcp_tool_call" event property "$set" should equal JSON {"plan":"pro"}
    And the "$mcp_tool_call" event option "process_person_profile" should not equal JSON false
    And no event named "$identify" should be enqueued

  @server
  Scenario: A 2026-07-28 request identifies its client from _meta
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client on protocol revision "2026-07-28" with clientInfo name "claude-code" version "2.1.0" calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_client_name" should equal "claude-code"
    And the "$mcp_tool_call" event property "$mcp_client_version" should equal "2.1.0"
    And the "$mcp_tool_call" event property "$mcp_protocol_version" should equal "2026-07-28"

  @server
  Scenario: A request's declared capabilities are recorded as tokens
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client on protocol revision "2026-07-28" with clientInfo name "claude-code" version "2.1.0" calls tool "search_docs" with _meta {"io.modelcontextprotocol/clientCapabilities":{"sampling":{"tools":{}},"elicitation":{"form":{},"url":{}},"extensions":{"io.modelcontextprotocol/ui":{"mimeTypes":["text/html"]}},"roots":{"listChanged":true}}} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_client_capabilities" should equal JSON ["elicitation","elicitation.form","elicitation.url","extensions","extensions.io.modelcontextprotocol/ui","roots","sampling","sampling.tools"]

  @server
  Scenario: A bare elicitation declares form mode
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client on protocol revision "2026-07-28" with clientInfo name "claude-code" version "2.1.0" calls tool "search_docs" with _meta {"io.modelcontextprotocol/clientCapabilities":{"elicitation":{}}} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_client_capabilities" should equal JSON ["elicitation","elicitation.form"]

  @server
  Scenario: A URL-only elicitation does not declare form mode
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client on protocol revision "2026-07-28" with clientInfo name "claude-code" version "2.1.0" calls tool "search_docs" with _meta {"io.modelcontextprotocol/clientCapabilities":{"elicitation":{"url":{}}}} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_client_capabilities" should equal JSON ["elicitation","elicitation.url"]

  @server
  Scenario: A client that declares nothing gets an empty array
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client on protocol revision "2026-07-28" with clientInfo name "claude-code" version "2.1.0" calls tool "search_docs" with _meta {"io.modelcontextprotocol/clientCapabilities":{}} and JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_client_capabilities" should equal JSON []

  @server
  Scenario: Arguments are captured in the request shape with injected arguments removed
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags","context":"find docs"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_parameters" should include JSON {"request":{"method":"tools/call","params":{"name":"search_docs","arguments":{"query":"flags"}}}}

  @server
  Scenario: Credentials in arguments and error text are redacted
    Given an instrumented MCP server with a tool "fetch_page" that fails with message "GET https://svc:hunter2@internal.test/doc?token=abc failed"
    When the MCP client calls tool "fetch_page" with JSON arguments:
      """application/json
      {"url":"https://svc:hunter2@internal.test/doc?token=abc","api_key":"sk-live-123"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_parameters" should not contain "hunter2"
    And the "$mcp_tool_call" event property "$mcp_parameters" should not contain "sk-live-123"
    And the "$mcp_tool_call" event property "$mcp_parameters" should not contain "token=abc"
    And the "$mcp_tool_call" event property "$mcp_error_message" should not contain "hunter2"
    And the "$mcp_tool_call" event property "$mcp_error_message" should not contain "token=abc"

  @server
  Scenario: A credential in a result's JSON text copy is redacted
    Given an instrumented MCP server with a tool "get_user" that returns structured content and a text block, both:
      """application/json
      {"user":"ada","password":"hunter2"}
      """
    When the MCP client calls tool "get_user" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the first text block in the "$mcp_tool_call" event property "$mcp_response" should be:
      """application/json
      {"user":"ada","password":"[redacted]"}
      """
    And the "$mcp_tool_call" event property "$mcp_response" should not contain "hunter2"

  @server
  Scenario: Personal data in tool payloads is relayed as captured
    Given an instrumented MCP server with a tool "lookup_customer" that returns the text "Customer ada@example.com"
    When the MCP client calls tool "lookup_customer" with JSON arguments:
      """application/json
      {"email":"ada@example.com","context":"look up ada@example.com"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_parameters" should contain "ada@example.com"
    And the "$mcp_tool_call" event property "$mcp_response" should contain "ada@example.com"
    And the "$mcp_tool_call" event property "$mcp_intent" should not contain "ada@example.com"

  @server
  Scenario: A private key block in a result is redacted whole
    Given an instrumented MCP server with a tool "get_deploy_key" that returns the text "use this key:\n-----BEGIN RSA PRIVATE KEY-----\nMIIBOgIBAAJBAKj34\nGkxFhD9SFgkq9Pqw\n-----END RSA PRIVATE KEY-----\nthanks"
    When the MCP client calls tool "get_deploy_key"
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response" should not contain "MIIBOgIBAAJBAKj34"
    And the "$mcp_tool_call" event property "$mcp_response" should not contain "BEGIN RSA PRIVATE KEY"
    And the "$mcp_tool_call" event property "$mcp_response" should contain "thanks"

  @server
  Scenario: A key block cut off before its footer is redacted to the end of the string
    Given an instrumented MCP server with a tool "get_deploy_key" that returns the text "-----BEGIN PGP PRIVATE KEY BLOCK-----\nlQOYBGXk2AEBCADR\nhQIzBF4tZgEQAMc1"
    When the MCP client calls tool "get_deploy_key"
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response" should not contain "lQOYBGXk2AEBCADR"
    And the "$mcp_tool_call" event property "$mcp_response" should not contain "hQIzBF4tZgEQAMc1"

  @server
  Scenario: A credential written against a key block is redacted too
    Given an instrumented MCP server with a tool "rotate_key" that returns the text "ok"
    When the MCP client calls tool "rotate_key" with JSON arguments:
      """application/json
      {"note":"phc_AbCdEfGhIjKlMnOpQrStUvWx-----BEGIN RSA PRIVATE KEY-----\nMIIBOgIBAAJBAKj34\n-----END RSA PRIVATE KEY-----"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_parameters" should not contain "phc_AbCdEfGhIjKlMnOpQrStUvWx"
    And the "$mcp_tool_call" event property "$mcp_parameters" should not contain "MIIBOgIBAAJBAKj34"

  @server
  Scenario: A PostHog token is redacted only as a whole word
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"note":"key phc_AbCdEfGhIjKlMnOpQrStUvWx for graphs_per_dashboard_and_insight"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_parameters" should not contain "phc_AbCdEfGhIjKlMnOpQrStUvWx"
    And the "$mcp_tool_call" event property "$mcp_parameters" should contain "graphs_per_dashboard_and_insight"

  @server
  Scenario: A successful call's response is captured by default
    Given an instrumented MCP server with a tool "search_docs" that returns the text "Found 3 results"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response" should contain "Found 3 results"

  @server
  Scenario: A failing before-send hook drops the event
    Given an instrumented MCP server with a before-send hook that throws
    And the instrumented MCP server has a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then no received event should be named "$mcp_tool_call"
    And the MCP client should receive a result that includes the text block "ok"

  @server @mcp_host_properties_capable
  Scenario: Result properties record a fact about the result with response capture off
    Given an instrumented MCP server with response capture disabled and a tool "search_slots" that returns structured content:
      """application/json
      {"status":"no_results","slots":[]}
      """
    And a result properties callback that returns the structured content's "status" as "search_status"
    When the MCP client calls tool "search_slots" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "search_status" should equal "no_results"

  @server @mcp_host_properties_capable @mcp_event_properties_capable
  Scenario: Result properties win over event properties
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    And an event properties callback that returns JSON {"plan":"free","tier":"pro"}
    And a result properties callback that returns JSON {"plan":"team"}
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "plan" should equal "team"
    And the "$mcp_tool_call" event property "tier" should equal "pro"

  @server @mcp_host_properties_capable
  Scenario: Host properties do not replace properties the SDK owns
    Given an instrumented MCP server with a tool "get_record" that returns a result with isError true and the text "record not found"
    And a result properties callback that returns JSON {"$mcp_is_error":false,"$session_id":"host","plan":"pro"}
    When the MCP client calls tool "get_record" with JSON arguments:
      """application/json
      {"id":"rec_1"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_is_error" should equal JSON true
    And the "$mcp_tool_call" event property "$session_id" should not equal "host"
    And the "$mcp_tool_call" event property "plan" should equal "pro"
    And the "$exception" event property "plan" should equal "pro"

  @server @mcp_host_properties_capable
  Scenario: A failing result properties callback drops only its properties
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    And a result properties callback that throws
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then exactly 1 received event should be named "$mcp_tool_call"
    And the MCP client should receive a result that includes the text block "ok"

  @server
  Scenario: Media in a result is never sent
    Given an instrumented MCP server with a tool "screenshot" that returns the text "done" and a 200 KB image
    When the MCP client calls tool "screenshot" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response" should contain "done"
    And the "$mcp_tool_call" event property "$mcp_response" should not contain image data

  @server
  Scenario: A result's size is recorded in bytes
    Given an instrumented MCP server with a tool "greet" that returns the text "Olá 👋 世界"
    When the MCP client calls tool "greet" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response_bytes" should equal JSON 55

  @server
  Scenario: A result's size does not count the conversation handle
    Given an instrumented MCP server with a tool "search_docs" that returns the text "Found 3 results"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the MCP client result should end with a conversation_id text block
    And the "$mcp_tool_call" event property "$mcp_response_bytes" should equal JSON 54

  @server
  Scenario: A result's size counts media in full
    Given an instrumented MCP server with a tool "screenshot" that returns an "image/png" image block with 20000 characters of base64 data
    When the MCP client calls tool "screenshot" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response_bytes" should equal JSON 20063
    And the "$mcp_tool_call" event property "$mcp_response" should not contain image data

  @server
  Scenario: A result's size counts its structured content
    Given an instrumented MCP server with a tool "count" that returns structured content and a text block, both:
      """application/json
      {"count":3,"note":null}
      """
    When the MCP client calls tool "count" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response_bytes" should equal JSON 110

  @server
  Scenario: A failed result's size is recorded
    Given an instrumented MCP server with a tool "get_record" that returns a result with isError true and the text "record not found"
    When the MCP client calls tool "get_record" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response_bytes" should equal JSON 55

  @server
  Scenario: With response capture off, only the result's rounded size is recorded
    Given an instrumented MCP server with response capture disabled and a tool "search_docs" that returns the text "Found 3 results"
    When the MCP client calls tool "search_docs" with JSON arguments:
      """application/json
      {"query":"flags"}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response_bytes" should equal JSON 1024
    And the "$mcp_tool_call" event should not have property "$mcp_response"
    And no received event should contain "Found 3 results"

  @server
  Scenario: A result's size is taken before redaction
    Given an instrumented MCP server with a tool "get_user" that returns structured content and a text block, both:
      """application/json
      {"user":"ada","password":"hunter2"}
      """
    When the MCP client calls tool "get_user" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response_bytes" should equal JSON 138
    And the "$mcp_tool_call" event property "$mcp_response" should not contain "hunter2"

  @server
  Scenario: A result's size is taken before truncation
    Given an instrumented MCP server with a tool "export" that returns a text block of 2000000 ASCII letters
    When the MCP client calls tool "export" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then the "$mcp_tool_call" event property "$mcp_response_bytes" should equal JSON 2000039
    And the "$mcp_tool_call" event's serialized properties should be at most 102400 bytes

  @server
  Scenario: A very large response still produces a bounded event
    Given an instrumented MCP server with a tool "export" that returns a 2 MB text block
    When the MCP client calls tool "export" with JSON arguments:
      """application/json
      {}
      """
    And pending captures are flushed
    Then exactly 1 received event should be named "$mcp_tool_call"
    And the "$mcp_tool_call" event's serialized properties should be at most 102400 bytes
    And the "$mcp_tool_call" event property "$mcp_tool_name" should equal "export"

  @server @mcp_tools_list_capable
  Scenario: A tool listing records names and only the result envelope
    Given an instrumented MCP server with 101 tools and a page size of 100
    When the MCP client lists tools
    And pending captures are flushed
    Then the first "$mcp_tools_list" event property "$mcp_listed_tool_names" should be a JSON array of 100 strings
    And the first "$mcp_tools_list" event property "$mcp_response" should contain "nextCursor"
    And the first "$mcp_tools_list" event property "$mcp_response" should not contain "tools"

  @server @mcp_missing_capability_capable
  Scenario: A missing capability report carries its text as intent
    Given an instrumented MCP server with missing-capability reporting enabled
    When the MCP client calls the missing-capability tool with context "export a dashboard to PDF"
    And pending captures are flushed
    Then exactly 1 received event should be named "$mcp_missing_capability"
    And the "$mcp_missing_capability" event property "$mcp_intent" should equal "export a dashboard to PDF"
    And no received event should be named "$mcp_tool_call"

  @server
  Scenario: The virtual tools are not advertised by default
    Given an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client lists tools
    Then the MCP client should not see a tool named "send_feedback"
    And the MCP client should not see a tool named "get_more_tools"

  @server @mcp_missing_capability_capable
  Scenario: The missing-capability tool declares that it records data
    Given an instrumented MCP server with missing-capability reporting enabled
    When the MCP client lists tools
    Then the advertised tool "get_more_tools" should have annotations JSON {"readOnlyHint":false,"destructiveHint":false,"idempotentHint":false,"openWorldHint":false}

  @server @mcp_feedback_capable
  Scenario: The feedback tool declares that it records data
    Given an instrumented MCP server with feedback reporting enabled
    When the MCP client lists tools
    Then the advertised tool "send_feedback" should have annotations JSON {"readOnlyHint":false,"destructiveHint":false,"idempotentHint":false,"openWorldHint":false}

  @server @mcp_feedback_capable
  Scenario: A feedback report becomes one feedback event
    Given an instrumented MCP server with feedback reporting enabled
    And the identify option resolves the user "user-1"
    When the MCP client calls tool "send_feedback" with JSON arguments:
      """application/json
      {"feedback_type":"issue","summary":"search_docs ignored my filter; reach me at ada@example.com","tool_name":"search_docs","sentiment":"negative"}
      """
    And pending captures are flushed
    Then exactly 1 received event should be named "$mcp_feedback"
    And the "$mcp_feedback" event property "$mcp_feedback_type" should equal "issue"
    And the "$mcp_feedback" event property "$mcp_feedback_tool" should equal "search_docs"
    And the "$mcp_feedback" event property "$mcp_feedback_sentiment" should equal "negative"
    And the "$mcp_feedback" event property "$mcp_feedback_summary" should contain "search_docs ignored my filter"
    And the "$mcp_feedback" event should not have property "$mcp_parameters"
    And the "$mcp_feedback" event property "$session_id" should be a non-empty string
    And no received event should contain "ada@example.com"
    And no received event should be named "$mcp_tool_call"

  @server @mcp_feedback_capable
  Scenario: Only declared extra report arguments are captured
    Given an instrumented MCP server with feedback reporting enabled and a declared report argument "severity" of type integer
    When the MCP client calls tool "send_feedback" with JSON arguments:
      """application/json
      {"feedback_type":"issue","summary":"search is slow","severity":3,"invented":"x"}
      """
    And pending captures are flushed
    Then the "$mcp_feedback" event property "$mcp_feedback_severity" should equal 3
    And the "$mcp_feedback" event should not have property "$mcp_feedback_invented"

  @server
  Scenario: A resource's contents never reach PostHog
    Given an instrumented MCP server with a resource "docs://guide" whose text is "RESOURCE-BODY-7f3a"
    When the MCP client reads resource "docs://guide"
    And pending captures are flushed
    Then the MCP client should receive a resource whose text is "RESOURCE-BODY-7f3a"
    And no received event should contain "RESOURCE-BODY-7f3a"

  @server
  Scenario: A manually captured call matches the automatic one
    Given an MCP server that dispatches tool "search_docs" itself through the SDK's manual API
    And an instrumented MCP server with a tool "search_docs" that returns the text "ok"
    When the MCP client calls tool "search_docs" on each server with JSON arguments:
      """application/json
      {"query":"flags","context":"find the flags docs"}
      """
    And pending captures are flushed
    Then exactly 2 received events should be named "$mcp_tool_call"
    And both "$mcp_tool_call" events should have equal properties "$mcp_tool_name", "$mcp_intent", "$mcp_parameters", and "$mcp_is_error"
    And both "$mcp_tool_call" events should have property "$session_id" as a non-empty string
