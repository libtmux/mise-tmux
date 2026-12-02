# Changelog

Notable changes to `mise-tmux`.

## Unreleased

## 0.1.0 (2026-12-02)

Initial release of `libtmux/mise-tmux`, a Lua 5.1 `mise` tool plugin for
installing `tmux` releases, rolling previews, git refs, local patches, and
local source checkouts on Linux and macOS.

### hooks

- Add `mise` Lua 5.1 lifecycle hooks (`available`, `pre_install`,
  `post_install`, `env_keys`, `parse_legacy_file`) and `.tmux-version` support.
- Register `bin/tmux` and root `tmux` with `mise.cache.watch_files` in
  `EnvKeys` so `path:` checkouts refresh without stale cached `PATH`.
- Omit `hooks/mise_install_satisfied.lua` so `mise` isolates tool-option
  variants under `install_layout = "identity"`.

### releases

- Pin SHA-256 digests for `tmux/tmux-builds` prebuilt releases (`3.6a` through
  `3.8`, excluding `3.7`) and `tmux/tmux` source tarballs (`3.0a` through
  `3.8`) on Linux and macOS (`amd64` and `arm64`).
- Resolve `3.9`+ and rolling `preview` via the GitHub Releases API with
  mandatory 64-hex SHA-256 verification.
- Validate `configure_args`, `patches`, `source`, `repo`, and git refs during
  `PreInstall` so invalid options fail before download and during `mise lock`.

### build

- Support git `ref:`, `branch:`, `tag:`, and `rev:` builds, alternate `repo`
  forks, non-mutating local `source` checkouts, ordered local `patches`,
  custom `configure_args`, and custom version names via `base` or `git_ref`.
- Build bundled static `libevent 2.1.12` (SHA-256 verified in a private temp
  directory) automatically when system `libevent >= 2` is absent or when
  `bundle_libevent = true`.
- Auto-configure `utf8proc` and `jemalloc` flags on macOS `./configure`, stage
  `make install` in a space-free prefix, and run an isolated daemon smoke probe.

### packaging

- Add `packslip.toml` manifest and `mise run pack` task for portable `vfox`
  distribution.

### ci

- Pin Lua 5.1.5 in `.tool-versions` and configure `stylua`, `luacheck`,
  `lua-language-server`, `shellcheck`, and `actionlint` via `mise run check`.
- Add offline Lua 5.1 unit tests and an isolated `mise` permutation suite
  (`--fast` and full modes) covering Linux and macOS in GitHub Actions.
