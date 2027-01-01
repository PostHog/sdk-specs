## ADDED Requirements

### Requirement: A frame the SDK cannot normalize does not cost the stack trace

When the SDK turns a stack trace into `$exception_list[].stacktrace.frames`, a frame field it
cannot normalize SHALL NOT cost the frame, the other frames, or the stack trace. Normalizing
covers every transform the SDK applies to a field it has already read — percent-decoding a file
name, deriving a module, reading a line or column number, resolving a path. When a transform
fails, the SDK SHALL keep the field's value as written (or omit that one field where the contract
allows it) and SHALL keep every frame it parsed.

Percent-decoding is the known case: a `file://` URL is percent-encoded and SHALL be decoded, while
a plain filesystem path may contain a literal `%` that is not an escape. The SDK SHALL NOT let a
decoding failure on such a path remove the frame or the stack.

A failure while building one `$exception_list` entry SHALL NOT remove another entry, its
`stacktrace`, or its frames: the entry whose stack could not be parsed loses only its own
`stacktrace`, and the event SHALL still be captured under "Canonical capture-exception behavior".

This requirement does not change frame order ("Stack frame ordering"), entry order ("Exception
list ordering"), or the preference for an existing stack over a synthesized one ("Stack trace
preservation over synthesis"). It does not require the SDK to repair an unparseable stack line; a
line that matches no frame pattern is still skipped as before.

#### Scenario: A literal percent sign in a file path keeps the frames (@both)
- **GIVEN** an initialized SDK with a valid distinct id
- **AND** an error whose stack has a frame with the plain filesystem path "/srv/app/100%/handler.js"
  and a second frame with an ordinary path
- **WHEN** capture exception is called for the error
- **THEN** one event named "$exception" should be enqueued
- **AND** the enqueued exception's stacktrace should hold both frames
- **AND** the first frame's "filename" should be "/srv/app/100%/handler.js" as written

#### Scenario: A percent-encoded file URL is still decoded (@both)
- **GIVEN** an initialized SDK with a valid distinct id
- **AND** an error whose stack has a frame with the file URL "file:///srv/my%20app/handler.js"
- **WHEN** capture exception is called for the error
- **THEN** one event named "$exception" should be enqueued
- **AND** that frame's "filename" should be the decoded "/srv/my app/handler.js"

#### Scenario: One entry's unparseable stack leaves the other entries alone (@both)
- **GIVEN** an initialized SDK with a valid distinct id
- **AND** an error that carries a second error (a cause, a child, or an aggregate member) whose
  stack the SDK cannot parse, alongside a sibling error whose stack it can
- **WHEN** capture exception is called for the outer error
- **THEN** one event named "$exception" should be enqueued
- **AND** the event's "$exception_list" should still hold an entry for every error
- **AND** the sibling entry should keep its stacktrace frames
