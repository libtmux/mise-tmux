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
- State exact floors: minimum `mise` version, supported OS and architectures,
  and build tools required only for source or git builds.
- Document every tool option with its exact TOML type, default, and effect
  (including which options force a source build).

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

Use `Scope(type[detail]): concise description` per the organization guide.
Typical scopes are `PreInstall`, `PostInstall`, `releases`, `build`, `docs`,
`tests`, and `ci`.

[adr-0005]: https://github.com/libtmux/central/blob/master/docs/decisions/0005-readme-shape.md
[org-writing]: https://github.com/libtmux/.github/blob/main/WRITING.md
