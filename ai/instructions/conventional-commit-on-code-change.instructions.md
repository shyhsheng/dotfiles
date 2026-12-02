---
name: "Conventional Commit On Code Change"
description: "Use when adding, modifying, refactoring, or fixing files inside a git repository. Always commit the changes directly using a Conventional Commit message that includes a body."
applyTo: "**"
trigger: always_on
---
# Conventional Commit Requirement

When you add or modify any file that is inside a git repo, commit the change directly (`git add` the changed files, then `git commit`). Do not only suggest a commit message.
If the files are not in a git repo, or no files changed, do not commit.

## Required format

Use Conventional Commits format. The body is REQUIRED; a title-only commit is not allowed.

```
<type>(<optional-scope>): <description>

<body: what changed and why>

[optional footer(s)]
```

## Preferred types

Use one of these types when possible:
- `feat`
- `fix`
- `refactor`
- `perf`
- `docs`
- `test`
- `chore`

## Quality rules

- Keep type and scope lowercase.
- Keep subject concise and action-oriented.
- Use a scope that matches the changed area.
- Always include a body (blank line after subject) explaining what changed and why; hard-wrap every body line at 72 chars or fewer (insert real newlines; never one long line).
- Stage only the files you changed; do not include unrelated pre-existing changes.
- If there are multiple independent logical changes, make one commit per logical change.
- Pass the body with multiple `-m` flags or a heredoc, never a single `-m` title only.
- Do not push unless the user asks.
- Do not use `--no-verify` or amend existing commits unless the user asks.

## Examples

```
git commit -m "fix(api): handle null payload in webhook parser" \
  -m "Webhook parser crashed when payload was null. Return early
with a 400 response and add a regression test."
```

- `feat(auth): add refresh token rotation` (plus body)
- `refactor(core): split config loader into modules` (plus body)
- `chore(ci): standardize lint workflow steps` (plus body)
