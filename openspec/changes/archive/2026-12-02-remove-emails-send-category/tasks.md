## 1. Spec delta

- [x] 1.1 Remove **Send message category**
- [x] 1.2 Modify **Send code form** so the message category is no longer a code-form input
- [x] 1.3 Modify **Send request** so the code form body no longer holds `category`

## 2. Prose alignment (applied at archive, outside the requirement delta)

- [x] 2.1 Update the Purpose, the "Not covered" line, the code-form rows of the public surface and HTTP mapping tables, and the scheduled send's field list in `specs/emails/spec.md`

## 3. Acceptance feature

- [x] 3.1 Remove the message-category scenarios from `acceptance/public/emails.feature`

## 4. Validation

- [x] 4.1 Run `openspec validate --specs --strict` and archive the change into `specs/emails/spec.md`
