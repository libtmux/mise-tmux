# Contributing

Develop and verify `mise-tmux` without modifying your personal `mise`
configuration, tool installs, or running `tmux` servers.

## Prerequisites

Install [`mise`](https://mise.jdx.dev/) 2026.11.13 or newer on Linux or macOS
(`amd64` or `arm64`). [`.tool-versions`](../.tool-versions) pins Lua 5.1.5
(bundled with LuaRocks; on Debian and Ubuntu, compiling Lua 5.1.5 requires
`libreadline-dev`), and [`mise.toml`](../mise.toml) declares the lint and
type-checking tools:

```console
$ mise install
```

Install `luacheck` once into the pinned Lua 5.1.5 toolchain:

```console
$ mise exec -- luarocks install luacheck
```

Source-build integration tests additionally require a C compiler, `make`,
`pkg-config`, `bison` or `yacc`, and `ncurses` development headers
(`libncurses-dev` on Debian and Ubuntu; Xcode Command Line Tools on macOS). Git
ref and local-clone tests also require `git`, `autoconf`, and `automake`.

## Test loops

Measure the whole command, including setup. Keep network access and C compiles
out of the inner and mid loops:

| Loop | Budget | Target | Command | Scope |
| --- | --- | --- | --- | --- |
| Inner | < 5s | < 1s | `mise run test-unit` | Offline Lua 5.1 unit tests |
| Mid | < 30s | < 10s | `mise run check` | `stylua`, `luacheck`, `lua-language-server`, `shellcheck`, `actionlint`, unit tests |
| Outer (fast) | < 60s | < 20s | `mise run test-fast` | Isolated prebuilts, `preview`, `.tmux-version`, `path:`, `mise lock`, `packslip`, `vfox:file://`, fast negative controls |
| Outer (full) | < 5m | < 3m | `mise run test-integration` | All outer fast checks plus source builds, static `libevent`, patches, `install_layout = "identity"`, git/local clones |

## Validation gates

Run `stylua --check` (`syntax = "Lua51"` across `metadata.lua`, `hooks/`,
`lib/`, `types/`, and `tests/`), `luacheck` ([`.luacheckrc`](../.luacheckrc)),
`lua-language-server --checklevel=Warning` ([`.luarc.json`](../.luarc.json)),
`shellcheck`, and `actionlint`:

```console
$ mise run lint
```

Format Lua files with [`stylua.toml`](../stylua.toml):

```console
$ mise run format
```

Run the offline mid loop (lint, type checks, and Lua 5.1 unit tests):

```console
$ mise run check
```

Run the fast isolated `mise` outer check (no C compiler required):

```console
$ mise run test-fast
```

Run the full isolated end-to-end `mise` permutation suite:

```console
$ mise run test-integration
```

`tests/integration.sh` creates a fresh temporary root and overrides
`MISE_CONFIG_DIR`, `MISE_SYSTEM_CONFIG_DIR`, `MISE_GLOBAL_CONFIG_FILE`,
`MISE_DATA_DIR`, `MISE_CACHE_DIR`, `MISE_STATE_DIR`, `MISE_ENV_CACHE=0`, and
`MISE_YES=1`, while unsetting ambient `TMUX`, `TMUX_PANE`, `TMUX_TMPDIR`, and
`LIBTMUX_*` variables. Never link or test this plugin directly inside your home
directory.

## Pinning a new tmux release

Future releases (`3.9` and newer) already resolve via the GitHub Releases API
when GitHub exposes `asset.digest` SHA-256 values. Pinning a release in
[`lib/releases.lua`](../lib/releases.lua) removes that API dependency so
`mise install` and `mise lock` work offline and without GitHub API rate limits:

1. Check the official source tarball digest on
   [tmux/tmux releases](https://github.com/tmux/tmux/releases) and compare it
   with `libtmux/.github/actions/build-tmux/tmux-releases.json`.
2. Check the four platform archive digests (`linux-x86_64`, `linux-arm64`,
   `macos-x86_64`, `macos-arm64`) on
   [tmux/tmux-builds releases](https://github.com/tmux/tmux-builds/releases) if
   prebuilt binaries were published for that version.
3. Prepend the entry (newest first) to `M.PINNED` in `lib/releases.lua` with
   its RFC 3339 `published_at` timestamp from `tmux/tmux`.
4. Update unit tests in `tests/unit_test.lua` and run `mise run ci`.

## Packaging with packslip

[`packslip.toml`](../packslip.toml) declares a portable `vfox` plugin tarball
at `dist/mise-tmux.tar.gz`. Build the archive locally from `HEAD` via
`git archive` (falling back to `tar` before an initial commit):

```console
$ mise run pack
```

Verify the archive contains `metadata.lua` at the root, `hooks/`, `lib/`, and
`LICENSE`, with no symlinks or `.git` directory. Both `mise run test-fast` and
`mise run test-integration` unpack this archive into a fresh directory and
verify it installs tmux.

## Pull requests

Follow the commit format, changelog rules, and Markdown wrapping in
[WRITING.md](WRITING.md). Run `mise run check` and `mise run test-integration`
before opening a pull request, and state clearly if any platform check (such as
macOS) was not run locally.
