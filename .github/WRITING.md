# Writing

This file adds `mise-tmux`-specific rules to the organization guide in
[`libtmux/.github/WRITING.md`][org-writing], which governs voice, plain
CommonMark, 80-column wrapping, `console` blocks, [README shape][adr-0005],
lowercase `tmux`, the three-gate source-comment ceiling, slop prevention, and
commit format. [CONTRIBUTING.md](CONTRIBUTING.md) governs tooling and workflow.

## README and plugin documentation

Apply the shared README shape with these plugin additions:

- Open with the centered `<!-- libtmux-logo -->` block and link only live URLs
  that return HTTP 200 (never link private repos or unpublished registries).
- Keep the README tagline and GitHub repository description short and plain
  (such as `mise tool plugin for tmux`): avoid colon-separated feature dumps
  and checksum hype (`SHA-256-verified`, `verified source`). Checksum
  verification is baseline hygiene, not hero marketing copy.
- Put pre-1.0 status and the runtime floor in plain text rather than a
  blockquote, and lead quickly into copy-pasteable install commands (`vfox:`,
  `mise.toml`, `mise plugins install`, and `mise plugins update`).
- Put source and git compiler dependencies in a dedicated requirements section
  with per-OS install commands (`apt-get`, `dnf`, `xcode-select`, `brew`), not
  ahead of `Quick start`.
- Document every tool option with its exact TOML type, default, and effect
  (including which options force a source build), without dumping internal
  environment-variable resolution order.
- Keep `What it leaves out` and platform support factual for users: never
  narrate local development tests or defend against hypothetical reviewers.

## LuaCATS, comments, and errors

Annotate module exports, plan tables, and hook signatures with LuaCATS
(`---@class`, `---@field`, `---@param`, `---@return`). Keep comments that
record non-obvious `mise` or build invariants (JSON `null` sentinels,
stringified booleans, macOS socket length limits, and staged install prefixes).

Raise user-facing errors with `error(msg, 0)` so internal Lua file paths stay
hidden. Name the failed operation, offending input or option, and actionable
fix when one exists.

## Changelog and commits

Group `## Unreleased` entries in [`CHANGELOG.md`](../CHANGELOG.md) under
lowercase affected areas (`hooks`, `releases`, `build`, `packaging`, `docs`,
`ci`). Mark breaking option or default changes with their migration in the same
bullet.

A final release entry explains the complete net user-facing delta since the
previous final release, excluding prereleases (`alpha`, `beta`, `rc`). Fold
intervening prerelease changes under the final release heading, remove
superseded prerelease headings, drop prerelease-only churn, and never write a
promotion stub. See
[`libtmux/.github` `WRITING.md`](https://github.com/libtmux/.github/blob/main/WRITING.md#changelog-and-release-notes).

Use `Scope(type[detail]): concise description` per the organization guide.
Typical scopes are `PreInstall`, `PostInstall`, `releases`, `build`, `docs`,
`tests`, and `ci`.

[adr-0005]: https://github.com/libtmux/central/blob/master/docs/decisions/0005-readme-shape.md
[org-writing]: https://github.com/libtmux/.github/blob/main/WRITING.md
