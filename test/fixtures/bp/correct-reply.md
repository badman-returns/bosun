## 1. Use the Money type for every price
Rung: type
Evidence: claude · 00000000-0000-4000-8000-000000000001 · turn 12, a price was a raw float.
Higher rungs: architecture does not work, because prices come from many forms.

```text
ship: example-repo: make `price` fields the `Money` type. Acceptance: the type check fails on the past mistake and passes after the fix.
```

## 2. Run the schema check before a migration
Rung: test or hook
Evidence: claude · 00000000-0000-4000-8000-000000000003 · turn 4, a migration skipped the check.
Higher rungs: architecture, type and lint do not see the migration order.

```text
ship: example-repo: run the schema check in a pre-push hook and in CI. Acceptance: the hook fails on the past mistake.
```
