<!-- libtmux-logo -->
<div align="center">
  <picture>
    <source srcset="assets/logo.svg" type="image/svg+xml">
    <img src="assets/logo.png" width="128" height="128" alt="mise-tmux — libtmux for mise">
  </picture>
</div>
<!-- /libtmux-logo -->

<div align="center">

# mise-tmux

A [mise](https://mise.jdx.dev/) plugin for installing and managing
[tmux](https://github.com/tmux/tmux) versions — prebuilt releases, source
builds, git refs, and local checkouts.

[![CI](https://github.com/libtmux/mise-tmux/actions/workflows/ci.yml/badge.svg)](https://github.com/libtmux/mise-tmux/actions/workflows/ci.yml)
[![libtmux.org](https://img.shields.io/badge/family-libtmux.org-8B2252)](https://libtmux.org/)
[![license](https://img.shields.io/badge/license-MIT-8B2252)](LICENSE)

</div>

Needs `mise` 2026.11.13 or newer on Linux or macOS (`amd64` or `arm64`).
Releases are numbered `0.1.N`; options and defaults may change before 1.0, and
the [changelog](CHANGELOG.md) marks each break.

## Quick start

Use the plugin directly with the [`vfox:`](https://vfox.dev/) backend:

```console
$ mise use vfox:libtmux/mise-tmux@3.8
```

Or register it as `tmux` in `mise.toml` (pin a ref with `#<ref>` to lock the
plugin version):

```toml
[plugins]
tmux = "https://github.com/libtmux/mise-tmux"

[tools]
tmux = "3.8"
```

Install tmux:

```console
$ mise install
```

Check the installed version:

```console
$ mise exec -- tmux -V
```

Or install the plugin from the command line:

```console
$ mise plugins install tmux https://github.com/libtmux/mise-tmux
```

Then activate a release in the current directory:

```console
$ mise use tmux@3.8
```

`[plugins]` selects the repository for new installs; update an already
installed plugin with `mise plugins update tmux`.

## Versions

`mise ls-remote tmux` lists releases from `3.0a` onward plus the rolling
`preview` build. Releases `3.6a` and newer (except `3.7`) install prebuilt
binaries from `tmux/tmux-builds` with no compiler required.

Install an older release (compiled from source; see
[Source build requirements](#source-build-requirements)):

```console
$ mise install tmux@3.5a
```

Track upstream `master` with the rolling prebuilt `preview` build:

```console
$ mise install tmux@preview
```

Force a source build of any release with custom `./configure` flags:

```toml
[tools.tmux]
version = "3.8"
compile = true
configure_args = ["--disable-utf8proc"]
```

Read `.tmux-version` files in a project by enabling `mise`'s idiomatic file
setting:

```toml
[settings]
idiomatic_version_file_enable_tools = ["tmux"]
```

## Git refs, patches, and local checkouts

Build any upstream commit, tag, branch, or pull request ref with `ref:`,
`branch:`, `tag:`, or `rev:`:

```console
$ mise install tmux@rev:ce276a1d26271725d8164967cccba4ed11fe2bec
```

Give a patched release a custom version name so it installs beside stock
releases:

```toml
[tools.tmux]
version = "3.8-patched"
base = "3.8"
patches = ["./patches/fix.patch"]
```

Build a pull request under its own name:

```toml
[tools.tmux]
version = "pr-4559"
git_ref = "refs/pull/4559/head"
```

Build a branch from a fork:

```toml
[tools.tmux]
version = "my-fork"
repo = "https://github.com/user/tmux.git"
git_ref = "topic-branch"
```

Build from a local tmux checkout (including uncommitted edits) without touching
your working tree:

```toml
[tools.tmux]
version = "local-wip"
source = "../tmux"
```

Use an already-built binary with `mise`'s built-in `path:` backend (supports
both `<prefix>/bin/tmux` and an uninstalled checkout containing `./tmux`):

```toml
[tools]
tmux = "path:../tmux"
```

To reuse the same version string across different tool options (such as stock
and patched `3.8`), enable `mise`'s experimental identity layout (`mise installs
migrate tmux` migrates existing installs):

```toml
[settings]
experimental = true
install_layout = "identity"
```

## Test matrix

In `mise`'s default install layout, each release installs to
`<MISE_DATA_DIR>/installs/tmux/<version>/bin/tmux`, matching
`LIBTMUX_TMUX_MATRIX` in `libtmux` test suites:

```console
$ mise install tmux@3.3a tmux@3.5a tmux@3.8
```

Point the matrix runner at that installs directory:

```console
$ export LIBTMUX_TMUX_MATRIX=\
    "${MISE_DATA_DIR:-$HOME/.local/share/mise}/installs/tmux"
```

## Tool options

| Option | Type | Default | Effect |
| --- | --- | --- | --- |
| `compile` | bool | `false` | Build from the `tmux/tmux` source tarball even when a prebuilt exists |
| `base` | string | none | Base tmux release (such as `"3.8"`) for a custom version name; forces a source build |
| `repo` | string | `https://github.com/tmux/tmux.git` | Alternate git remote URL for git builds |
| `source` | string | none | Local tmux checkout directory (copied to a temp build dir; never modified) |
| `git_ref` | string | none | Git ref in `repo` or `source` for a custom version name (branches, tags, commits, `refs/pull/<n>/head`) |
| `patches` | string[] | `[]` | Ordered local patch files applied before `./configure`; forces a source build |
| `configure_args` | string[] | `[]` | Extra arguments passed to `./configure` (install-dir flags refused); forces a source build |
| `bundle_libevent` | bool | `false` | Force a source build with static `libevent 2.1.12` (also auto-enabled when system `libevent >= 2` is absent) |
| `skip_smoke_test` | bool | `false` | Skip the isolated daemon probe after `tmux -V` |

Relative paths in `patches` and `source` resolve from the `mise.toml` directory
(prefix with `{{ config_root }}/` when installing from subdirectories).

## Source build requirements

Prebuilt releases (`3.6a` and newer, except `3.7`, plus `preview`) need no build
tools. Source builds need a C compiler, `make`, `pkg-config`, `bison` or `yacc`,
and `ncurses` headers; missing `libevent` builds statically on demand.

Git and local checkout builds also need `git`, `autoconf`, and `automake`.

Debian and Ubuntu:

```console
$ sudo apt-get install build-essential bison libncurses-dev pkg-config \
    autoconf automake
```

Fedora and RHEL:

```console
$ sudo dnf install gcc make bison ncurses-devel pkgconf-pkg-config \
    autoconf automake
```

macOS:

```console
$ xcode-select --install
```

For git or local checkout builds on macOS, install autotools and `pkg-config`:

```console
$ brew install autoconf automake pkg-config
```

## What it leaves out

- **Windows.** tmux targets POSIX systems; `mise-tmux` supports Linux and macOS
  (`amd64` and `arm64`).
- **System package installs.** Missing compilers or headers fail with an error
  rather than invoking `apt`, `dnf`, or `brew`.

## Platform support and license

- Linux (`amd64`, `arm64`)
- macOS (`amd64`, `arm64`)

Released under the [MIT License](LICENSE). Part of
[libtmux](https://libtmux.org/); see [CONTRIBUTING.md](.github/CONTRIBUTING.md)
for local development, testing, and pinning new releases.
