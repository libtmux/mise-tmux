# AGENTS.md

Rules for `mise-tmux`, a Lua 5.1 [mise](https://mise.jdx.dev/) tool plugin that
installs tmux releases, rolling previews, git refs, local patches, and local
source checkouts.

Follow the conventions already in the tree, and keep a change scoped to what
was asked for.

## What is here

| Path | What it is |
| --- | --- |
| `metadata.lua` | Plugin identity and `.tmux-version` declaration |
| `hooks/` | `mise` lifecycle hooks (`available`, `pre_install`, `post_install`, `env_keys`, `parse_legacy_file`) |
| `lib/releases.lua` | Pinned release digests, platform mapping, option validation, GitHub API lookup, and install router |
| `lib/build.lua` | Shell quoting, source staging, patch application, static `libevent` fallback, compile, and daemon smoke test |
| `types/mise-plugin.lua` | LuaCATS declarations for `mise`'s embedded Lua 5.1 runtime |
| `tests/` | Offline Lua 5.1 unit tests (`unit_test.lua`) and isolated `mise` permutation suite (`integration.sh`) |
| `.tool-versions` | Pinned Lua 5.1.5 development runtime |
| `.luacheckrc`, `.luarc.json`, `stylua.toml` | Lua 5.1 lint, LuaCATS type-check, and formatting configuration |
| `packslip.toml` | Portable `vfox` plugin artifact manifest |
| `assets/` | Mise Burgundy logo SVG, 512px PNG, and provenance from the libtmux logo kit |

`hooks/mise_install_satisfied.lua` is omitted on purpose. In `mise`'s vfox
backend, omitting that hook allows `install_layout = "identity"` to isolate
install directories by tool options automatically.

## Which policy applies

- Documentation, prose, Lua comments, error messages, `CHANGELOG.md`, and
  commit messages: [.github/WRITING.md](.github/WRITING.md)
- Local setup, isolated testing, linting, pinning new tmux releases, and
  packaging: [.github/CONTRIBUTING.md](.github/CONTRIBUTING.md)
- Reporting or assessing a vulnerability:
  [`libtmux/.github/SECURITY.md`][org-security]

Each file is the single home for its subject.

## Plugin invariants

- **Lua 5.1 only.** `mise` runs plugin hooks in an embedded Lua 5.1 VM. Avoid
  Lua 5.2+ syntax (`goto`, `//`, `table.unpack`, `utf8`, `bit32`).
- **Keep `PreInstall` pure.** `mise lock --platform ...` calls `PreInstall`
  with synthetic `RUNTIME.osType` and `RUNTIME.archType`. Never probe the host
  OS, read host binaries, or run shell commands in `PreInstall`.
- **Never download without a SHA-256.** Every `url` returned from `PreInstall`
  and every bundled dependency downloaded in `PostInstall` must carry a
  verified 64-hex SHA-256 digest. Refuse remote unverified patches.
- **Keep `PostInstall` offline for already-downloaded releases.** Never repeat
  GitHub API requests made in `PreInstall`.
- **Quote every shell interpolation.** Pass user values through
  `build.shell_quote`, reject `--prefix` and install-directory flags in
  `configure_args`, avoid unchecked `/bin/sh` pipes, and clear ambient `GIT_*`
  and `TMUX*` variables before invoking `git` or probing `tmux`.
- **Compare boolean tool options explicitly.** `mise` passes top-level TOML
  booleans as strings (`"false"` is truthy in Lua). Always use
  `releases.bool_option`.
- **Compare JSON `null` explicitly.** `json.decode("null")` returns a truthy
  sentinel userdata, not `nil`.
- **Never mutate a developer's `source` tree or ambient `mise` state.** Stage
  builds, `libevent` verification, and daemon probes in private temporary
  directories cleaned up inside a `pcall` guard.

## Change discipline

- Make the smallest coherent change that solves the verified problem; keep
  unrelated cleanup out of it.
- Reuse an existing file, helper, or test before adding a new one.
- Add a file only for a durable boundary, not for a single-use helper.
- A passing gate is evidence only once it has been shown capable of failing.
  Pair a new test with a deliberate break that proves it bites.

## Merging pull requests

Use a descriptive subject ending in the PR number: `Title (#PRNUM)`. Follow it
with `what:` and `why:` sections describing the change and its reason. Never
use GitHub's default `Merge pull request ...` subject.

Pass the subject and body explicitly to the merge command, then read back the
resulting commit message before starting another merge.

[org-security]: https://github.com/libtmux/.github/blob/main/SECURITY.md
