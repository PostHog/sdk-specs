## 1. Spec delta

- [x] 1.1 Modify **Send request** so the code-form body covers `cc`, `bcc`, `sensitive`, `tracking` and `attachments`
- [x] 1.2 Modify **Send code form** to describe the new fields and the `capture_engagement` and `tracking` pair
- [x] 1.3 Modify **Argument checks** for a blank recipient, blank addresses, `sensitive` and `tracking`
- [x] 1.4 Add **Attachments**, **Attachment upload** and **Attachment upload failure**
- [x] 1.5 Modify **Retryable responses** for `upload_quota_exceeded` and storage errors on an upload
- [x] 1.6 Modify **Error names** for SDK errors without an HTTP status and for `attachment_upload_failed`
- [x] 1.7 Modify **Shutdown** for an SDK whose calls block the caller's thread

## 2. Prose alignment (applied at archive, outside the requirement delta)

- [x] 2.1 Update the "Not covered" line, the public surface table, the HTTP mapping table and the Error names table in `specs/emails/spec.md`

## 3. Validation

- [x] 3.1 Check each requirement against the source of the eight server SDKs on their default branches
- [x] 3.2 Run `openspec validate --specs --strict`
- [x] 3.3 Archive the change into `specs/emails/spec.md`
