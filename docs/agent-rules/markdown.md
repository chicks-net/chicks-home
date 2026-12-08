# Markdown Rules

Shared rules for Markdown files in any repository. Every Markdown file in this
directory is loaded globally by Claude Code and OpenCode, so keep repo-specific
guidance elsewhere.

- **File extension**: Markdown files use the `.md` extension.
- **Linting**: Must pass `markdownlint-cli2` validation. Run it with
  `markdownlint-cli2`, no `npx` needed.
- **Line length in general**: Aim for 80-100 characters.
- **Line length for GitHub comments, PR descriptions, issue bodies, and review
  comments**: Write each paragraph as a single long line. GitHub renders single
  newlines in comments and PR bodies as hard line breaks, so wrapping produces
  ragged text.
- **Headers**: Use ATX style (`#`, `##`, etc.).
- **Code blocks**: Use fenced code blocks with a language specification.
