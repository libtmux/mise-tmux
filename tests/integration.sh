#!/usr/bin/env bash
# Isolated end-to-end permutation suite for mise-tmux.
# Never reads or writes the caller's ~/.config/mise or ~/.local/share/mise.
# Pass --fast to skip C-compile permutations (no compiler required).
set -euo pipefail

FAST_MODE=0
for arg in "$@"; do
    case "$arg" in
        --fast)
            FAST_MODE=1
            ;;
        -h | --help)
            printf 'Usage: %s [--fast]\n' "$0"
            exit 0
            ;;
        *)
            printf 'Unknown argument: %s\n' "$arg" >&2
            exit 2
            ;;
    esac
done

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_BASE="${TMPDIR:-/tmp}"
WORK_ROOT="$(mktemp -d "${TMP_BASE%/}/mise-tmux-it.XXXXXX")"

cleanup() {
    rm -rf "$WORK_ROOT"
}
trap cleanup EXIT

# Strip ambient mise/tmux/libtmux state so tests are hermetic.
unset TMUX TMUX_PANE TMUX_TMPDIR || true
while IFS='=' read -r k _; do
    case "$k" in
        MISE_* | LIBTMUX_*) unset "$k" || true ;;
    esac
done < <(env)

export HOME="$WORK_ROOT/home"
export MISE_CONFIG_DIR="$WORK_ROOT/mise-config"
export MISE_SYSTEM_CONFIG_DIR="$WORK_ROOT/mise-system"
export MISE_GLOBAL_CONFIG_FILE="$MISE_CONFIG_DIR/config.toml"
export MISE_DATA_DIR="$WORK_ROOT/mise data"
export MISE_CACHE_DIR="$WORK_ROOT/mise-cache"
export MISE_STATE_DIR="$WORK_ROOT/mise-state"
export MISE_ENV_CACHE=0
export MISE_YES=1
export MISE_TRUSTED_CONFIG_PATHS="$WORK_ROOT"
export MISE_USE_VERSIONS_HOST=0

mkdir -p "$HOME" "$MISE_CONFIG_DIR" "$MISE_SYSTEM_CONFIG_DIR" \
    "$MISE_DATA_DIR" "$MISE_CACHE_DIR" "$MISE_STATE_DIR"

# Optional caller-supplied userspace toolchain (e.g., non-root bison/yacc).
if [[ -n "${TEST_TMUX_EXTRA_PATH:-}" ]]; then
    export PATH="${TEST_TMUX_EXTRA_PATH}:$PATH"
fi
if [[ -n "${TEST_TMUX_BISON_PKGDATADIR:-}" ]]; then
    export BISON_PKGDATADIR="${TEST_TMUX_BISON_PKGDATADIR}"
fi

pass_count=0
skip_count=0

step() {
    printf '\n=== %s ===\n' "$1"
}

pass() {
    pass_count=$((pass_count + 1))
    printf 'PASS: %s\n' "$1"
}

skip() {
    skip_count=$((skip_count + 1))
    printf 'SKIP: %s\n' "$1"
}

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

assert_contains() {
    local haystack="$1"
    local needle="$2"
    local label="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        fail "$label: expected '$needle' in '$haystack'"
    fi
}

check_dyn_links() {
    local bin="$1"
    local forbid_libevent="${2:-0}"
    local deps=""
    if [[ "$(uname -s)" == "Darwin" ]] && command -v otool >/dev/null 2>&1; then
        deps="$(otool -L "$bin" || true)"
    elif command -v ldd >/dev/null 2>&1; then
        deps="$(ldd "$bin" || true)"
    else
        return 0
    fi
    if [[ "$deps" == *"mise-tmux-build"* || "$deps" == *"not found"* ]]; then
        fail "$bin links against temporary or missing shared library: $deps"
    fi
    if [[ "$forbid_libevent" == "1" && "$deps" == *"libevent"* ]]; then
        fail "$bin unexpectedly dynamically links libevent with bundle_libevent=true: $deps"
    fi
}

step "Link local plugin in isolated MISE_DATA_DIR"
mise plugins link --force tmux "$REPO_ROOT"
pass "plugin linked"

step "1. mise ls-remote ordering and latest resolution"
remote_list="$(mise ls-remote tmux)"
assert_contains "$remote_list" "3.0a" "ls-remote includes 3.0a"
assert_contains "$remote_list" "3.8" "ls-remote includes 3.8"
assert_contains "$remote_list" "preview" "ls-remote includes preview"
# Oldest-first ordering check: 3.0a must precede 3.8.
line_30a="$(printf '%s\n' "$remote_list" | grep -n '^3\.0a$' | cut -d: -f1)"
line_38="$(printf '%s\n' "$remote_list" | grep -n '^3\.8$' | cut -d: -f1)"
if [[ -z "$line_30a" || -z "$line_38" || "$line_30a" -ge "$line_38" ]]; then
    fail "expected 3.0a before 3.8 in ls-remote (got lines $line_30a vs $line_38)"
fi
latest_ver="$(mise latest tmux)"
if [[ "$latest_ver" == "preview" ]]; then
    fail "mise latest tmux resolved to rolling 'preview' instead of a stable release"
fi
pass "ls-remote ordering (3.0a@$line_30a < 3.8@$line_38, latest=$latest_ver)"

step "2. Prebuilt fast path (tmux@3.8)"
mise install tmux@3.8
out_38="$(mise exec tmux@3.8 -- tmux -V)"
assert_contains "$out_38" "tmux 3.8" "tmux@3.8 version"
bin_38="$MISE_DATA_DIR/installs/tmux/3.8/bin/tmux"
[[ -f "$bin_38" && ! -L "$bin_38" && -x "$bin_38" ]] || fail "expected regular executable $bin_38"
pass "prebuilt tmux@3.8 installed to bin/tmux"

step "3. Rolling preview channel (tmux@preview)"
mise install tmux@preview
out_prev="$(mise exec tmux@preview -- tmux -V)"
assert_contains "$out_prev" "tmux " "tmux@preview version"
pass "rolling preview installed ($out_prev)"

if [[ "$FAST_MODE" -eq 0 ]]; then
step "4. Source tarball + automatic libevent handling (tmux@3.5a)"
mise install tmux@3.5a
out_35a="$(mise exec tmux@3.5a -- tmux -V)"
assert_contains "$out_35a" "tmux 3.5a" "tmux@3.5a version"
bin_35a="$MISE_DATA_DIR/installs/tmux/3.5a/bin/tmux"
check_dyn_links "$bin_35a" 0
pass "source build tmux@3.5a succeeded with valid dynamic links"

step "5. Forced compile=true + bundle_libevent=true + configure_args on 3.8"
proj_compile="$WORK_ROOT/proj-compile"
mkdir -p "$proj_compile"
cat >"$proj_compile/mise.toml" <<'EOF'
[tools.tmux]
version = "3.8-src"
base = "3.8"
compile = true
bundle_libevent = true
configure_args = ["--disable-utf8proc"]
EOF
(cd "$proj_compile" && mise install && out="$(mise exec -- tmux -V)" && [[ "$out" == "tmux 3.8" ]])
bin_38_src="$MISE_DATA_DIR/installs/tmux/3.8-src/bin/tmux"
check_dyn_links "$bin_38_src" 1
pass "forced compile with bundle_libevent=true verified static libevent linkage"

step "6. Multi-patch ordering, symlinked patch, and paths with spaces (3.8-patched)"
proj_patch="$WORK_ROOT/proj with spaces"
mkdir -p "$proj_patch/my patches"
printf '%s\n' \
    'diff --git a/tmux.c b/tmux.c' \
    '--- a/tmux.c' \
    '+++ b/tmux.c' \
    '@@ -454,6 +454,6 @@ main(int argc, char **argv)' \
    ' 		case '\''h'\'':' \
    ' 			usage(0);' \
    ' 		case '\''V'\'':' \
    '-			printf("tmux %s\n", getversion());' \
    '+			printf("tmux %s-step1\n", getversion());' \
    ' 			exit(0);' \
    ' 		case '\''l'\'':' \
    >"$proj_patch/my patches/01 banner.patch"
printf '%s\n' \
    'diff --git a/tmux.c b/tmux.c' \
    '--- a/tmux.c' \
    '+++ b/tmux.c' \
    '@@ -454,6 +454,6 @@ main(int argc, char **argv)' \
    ' 		case '\''h'\'':' \
    ' 			usage(0);' \
    ' 		case '\''V'\'':' \
    '-			printf("tmux %s-step1\n", getversion());' \
    '+			printf("tmux %s-step1-step2\n", getversion());' \
    ' 			exit(0);' \
    ' 		case '\''l'\'':' \
    >"$WORK_ROOT/real-02.patch"
ln -s "$WORK_ROOT/real-02.patch" "$proj_patch/my patches/02 symlink.patch"
cat >"$proj_patch/mise.toml" <<'EOF'
[tools.tmux]
version = "3.8-patched"
base = "3.8"
patches = ["./my patches/01 banner.patch", "./my patches/02 symlink.patch"]
EOF
(
    cd "$proj_patch"
    mise install
    out_patched="$(mise exec -- tmux -V)"
    assert_contains "$out_patched" "tmux 3.8-step1-step2" "ordered multi-patch output"
)
# Ensure stock 3.8 was not clobbered.
[[ "$(mise exec tmux@3.8 -- tmux -V)" == "tmux 3.8" ]] || fail "stock 3.8 was clobbered"
pass "ordered multi-patch, symlinked patch, and space paths verified"

step "6b. Non-git patch fallback (PATH without git)"
if command -v patch >/dev/null 2>&1; then
    nogit_bin="$WORK_ROOT/nogit-bin"
    mkdir -p "$nogit_bin"
    IFS=':' read -ra path_dirs <<<"$PATH"
    for d in "${path_dirs[@]}"; do
        [[ -d "$d" ]] || continue
        for f in "$d"/*; do
            [[ -e "$f" && -x "$f" && ! -d "$f" ]] || continue
            base_cmd="$(basename "$f")"
            [[ "$base_cmd" == "git" ]] && continue
            [[ -e "$nogit_bin/$base_cmd" ]] || ln -s "$f" "$nogit_bin/$base_cmd"
        done
    done
    proj_nogit="$WORK_ROOT/proj-nogit-patch"
    mkdir -p "$proj_nogit"
    cp "$proj_patch/my patches/01 banner.patch" "$proj_nogit/one.patch"
    cat >"$proj_nogit/mise.toml" <<'EOF'
[tools.tmux]
version = "3.8-patch-cmd"
base = "3.8"
patches = ["./one.patch"]
EOF
    (
        cd "$proj_nogit"
        PATH="$nogit_bin" mise install
        out_nogit="$(mise exec -- tmux -V)"
        assert_contains "$out_nogit" "tmux 3.8-step1" "patch fallback output"
    )
    pass "portable patch -p1 -N fallback works without git on PATH"
else
    skip "non-git patch fallback (patch not installed)"
fi

step "7. Side-by-side variants under install_layout = identity"
proj_id_a="$WORK_ROOT/proj-id-a"
proj_id_b="$WORK_ROOT/proj-id-b"
mkdir -p "$proj_id_a" "$proj_id_b"
printf '%s\n' \
    'diff --git a/tmux.c b/tmux.c' \
    '--- a/tmux.c' \
    '+++ b/tmux.c' \
    '@@ -436,6 +436,6 @@ main(int argc, char **argv)' \
    ' 		case '\''h'\'':' \
    ' 			usage(0);' \
    ' 		case '\''V'\'':' \
    '-			printf("tmux %s\n", getversion());' \
    '+			printf("tmux %s-id-patched\n", getversion());' \
    ' 			exit(0);' \
    ' 		case '\''l'\'':' \
    >"$proj_id_b/id.patch"
cat >"$proj_id_a/mise.toml" <<'EOF'
[settings]
experimental = true
install_layout = "identity"

[tools]
tmux = "3.7c"
EOF
cat >"$proj_id_b/mise.toml" <<'EOF'
[settings]
experimental = true
install_layout = "identity"

[tools.tmux]
version = "3.7c"
patches = ["./id.patch"]
EOF
(cd "$proj_id_a" && mise install)
(cd "$proj_id_b" && mise install)
where_a="$(cd "$proj_id_a" && mise where tmux)"
where_b="$(cd "$proj_id_b" && mise where tmux)"
if [[ "$where_a" == "$where_b" ]]; then
    fail "identity layout collided: both resolved to $where_a"
fi
out_a="$(cd "$proj_id_a" && mise exec -- tmux -V)"
out_b="$(cd "$proj_id_b" && mise exec -- tmux -V)"
[[ "$out_a" == "tmux 3.7c" ]] || fail "identity stock expected tmux 3.7c, got $out_a"
assert_contains "$out_b" "3.7c-id-patched" "identity patched output"
pass "install_layout = identity isolated stock vs patched tmux@3.7c ($where_a vs $where_b)"
fi

step "8. Idiomatic .tmux-version file (with inline comment)"
idiom_ver="3.5a"
if [[ "$FAST_MODE" -eq 1 ]]; then
    idiom_ver="3.8"
fi
proj_idiom="$WORK_ROOT/proj-idiomatic"
mkdir -p "$proj_idiom"
cat >"$proj_idiom/mise.toml" <<'EOF'
[settings]
idiomatic_version_file_enable_tools = ["tmux"]
EOF
cat >"$proj_idiom/.tmux-version" <<EOF
# Project tmux pin
$idiom_ver # inline comment
EOF
out_idiom="$(cd "$proj_idiom" && mise exec -- tmux -V)"
[[ "$out_idiom" == "tmux $idiom_ver" ]] || fail ".tmux-version selected '$out_idiom', expected 'tmux $idiom_ver'"
pass ".tmux-version selected tmux $idiom_ver"

step "9. path: (prefix and root binary) and mise link"
flat_dir="$WORK_ROOT/local-flat-bin"
mkdir -p "$flat_dir"
cp "$bin_38" "$flat_dir/tmux"
proj_path="$WORK_ROOT/proj-path"
mkdir -p "$proj_path"
cat >"$proj_path/mise.toml" <<EOF
[tools]
tmux = "path:$flat_dir"
EOF
out_path="$(cd "$proj_path" && mise exec -- tmux -V)"
[[ "$out_path" == "tmux 3.8" ]] || fail "path: checkout expected tmux 3.8, got $out_path"

mise link tmux@custom-link "$MISE_DATA_DIR/installs/tmux/3.8"
out_link="$(mise exec tmux@custom-link -- tmux -V)"
[[ "$out_link" == "tmux 3.8" ]] || fail "mise link expected tmux 3.8, got $out_link"
pass "path: (uninstalled root ./tmux) and mise link both work"

step "10. mise lock cross-platform purity (4 platforms)"
proj_lock="$WORK_ROOT/proj-lock"
mkdir -p "$proj_lock"
cat >"$proj_lock/mise.toml" <<'EOF'
[tools]
tmux = "3.8"
EOF
(
    cd "$proj_lock"
    mise lock \
        --platform linux-x64 \
        --platform linux-arm64 \
        --platform macos-arm64 \
        --platform macos-x64
)
lock_text="$(cat "$proj_lock/mise.lock")"
for plat in linux-x64 linux-arm64 macos-arm64 macos-x64; do
    assert_contains "$lock_text" "$plat" "mise.lock has $plat"
done
assert_contains "$lock_text" "147849ff18b62a8aa3d5d8f75dd07c3f9fdfad529f932236afdec838fc1d15e1" "lock linux-x64 sha256"
assert_contains "$lock_text" "ec926bbf28ddf55d0dc7c9791d43e03e251ddab392d763f7fbb38d4b8408d051" "lock macos-arm64 sha256"
pass "mise lock resolved all 4 platforms purely from RUNTIME"

if [[ "$FAST_MODE" -eq 0 ]]; then
step "11. Git rev/branch/tag, source+git_ref, symlinked source, and dirty local builds"
if command -v autoconf >/dev/null 2>&1 && command -v automake >/dev/null 2>&1 \
    && (command -v bison >/dev/null 2>&1 || command -v yacc >/dev/null 2>&1); then
    seed_repo="${TEST_TMUX_LOCAL_REPO:-}"
    if [[ -z "$seed_repo" ]]; then
        seed_repo="$WORK_ROOT/upstream-tmux"
        git clone --quiet --depth 1 --branch 3.8 https://github.com/tmux/tmux.git "$seed_repo"
    fi

    # Build a disposable local git repo with a custom branch and tag.
    disp_repo="$WORK_ROOT/disposable-tmux"
    git clone --quiet --no-hardlinks "$seed_repo" "$disp_repo"
    git -C "$disp_repo" checkout -q -b topic-test
    git -C "$disp_repo" config user.email "test@example.com"
    git -C "$disp_repo" config user.name "Test"
    sed -i.bak 's/printf("tmux %s\\n", getversion());/printf("tmux %s-topic\\n", getversion());/' "$disp_repo/tmux.c"
    rm -f "$disp_repo/tmux.c.bak"
    git -C "$disp_repo" commit -q -am "Mark topic branch"
    topic_sha="$(git -C "$disp_repo" rev-parse HEAD)"
    git -C "$disp_repo" tag -a test-tag-1 -m "test tag"

    proj_git="$WORK_ROOT/proj-git"
    mkdir -p "$proj_git"
    cat >"$proj_git/mise.toml" <<EOF
[tools.tmux]
version = "rev:$topic_sha"
repo = "$disp_repo"
EOF
    out_rev="$(cd "$proj_git" && mise install && mise exec -- tmux -V)"
    assert_contains "$out_rev" "-topic" "git rev build output"

    cat >"$proj_git/mise.toml" <<EOF
[tools.tmux]
version = "branch:topic-test"
repo = "$disp_repo"
EOF
    out_branch="$(cd "$proj_git" && mise install && mise exec -- tmux -V)"
    assert_contains "$out_branch" "-topic" "git branch build output"

    cat >"$proj_git/mise.toml" <<EOF
[tools.tmux]
version = "tag:test-tag-1"
repo = "$disp_repo"
EOF
    out_tag="$(cd "$proj_git" && mise install && mise exec -- tmux -V)"
    assert_contains "$out_tag" "-topic" "git tag build output"

    # Custom version name with git_ref (e.g., refs/heads/... or refs/pull/.../head).
    cat >"$proj_git/mise.toml" <<EOF
[tools.tmux]
version = "pr-sim"
repo = "$disp_repo"
git_ref = "refs/heads/topic-test"
EOF
    out_pr="$(cd "$proj_git" && mise install && mise exec -- tmux -V)"
    assert_contains "$out_pr" "-topic" "custom version git_ref build output"

    # Dirty working tree + stale build outputs + symlinked source dir.
    sed -i.bak 's/-topic/-dirty-wip/' "$disp_repo/tmux.c"
    rm -f "$disp_repo/tmux.c.bak"
    printf 'stale broken makefile\n' >"$disp_repo/Makefile"
    printf 'stale obj\n' >"$disp_repo/tmux.o"
    printf 'stale bin\n' >"$disp_repo/tmux"
    ln -s "$disp_repo" "$WORK_ROOT/symlink-source"
    before_status="$(git -C "$disp_repo" status --porcelain)"

    # source + git_ref must export committed ref (-topic), ignoring dirty edits.
    cat >"$proj_git/mise.toml" <<EOF
[tools.tmux]
version = "local-ref"
source = "$WORK_ROOT/symlink-source"
git_ref = "topic-test"
EOF
    out_local_ref="$(cd "$proj_git" && mise install && mise exec -- tmux -V)"
    assert_contains "$out_local_ref" "-topic" "local source + git_ref output"

    # source without git_ref must build dirty edits, ignore stale artifacts, and not mutate source dir.
    cat >"$proj_git/mise.toml" <<EOF
[tools.tmux]
version = "local-wip"
source = "$WORK_ROOT/symlink-source"
EOF
    out_wip="$(cd "$proj_git" && mise install && mise exec -- tmux -V)"
    assert_contains "$out_wip" "-dirty-wip" "local dirty source build output"
    after_status="$(git -C "$disp_repo" status --porcelain)"
    [[ "$before_status" == "$after_status" ]] || fail "local source working tree was modified"
    [[ -f "$disp_repo/Makefile" && -f "$disp_repo/tmux.o" ]] || fail "local source stale files were modified"
    pass "git rev/branch/tag, source+git_ref, symlinked source, and dirty local builds"
else
    skip "git/local source builds (missing autoconf, automake, or bison/yacc)"
fi
fi

step "12. Packslip archive layout and standalone install"
pack_dir="$WORK_ROOT/pack-check"
pack_unpack="$pack_dir/unpacked"
pack_data="$WORK_ROOT/pack-data"
mkdir -p "$pack_dir" "$pack_unpack" "$pack_data"
if git -C "$REPO_ROOT" rev-parse --verify HEAD >/dev/null 2>&1; then
    (
        cd "$REPO_ROOT"
        git archive --format=tar HEAD metadata.lua hooks lib LICENSE | gzip -n >"$pack_dir/mise-tmux.tar.gz"
    )
else
    (
        cd "$REPO_ROOT"
        COPYFILE_DISABLE=1 tar -czf "$pack_dir/mise-tmux.tar.gz" metadata.lua hooks lib LICENSE
    )
fi
tar_list="$(tar -tzf "$pack_dir/mise-tmux.tar.gz")"
assert_contains "$tar_list" "metadata.lua" "packslip archive has metadata.lua at root"
assert_contains "$tar_list" "hooks/pre_install.lua" "packslip archive has hooks/"
assert_contains "$tar_list" "lib/releases.lua" "packslip archive has lib/"
if printf '%s\n' "$tar_list" | grep -qE '(^\.git/|CLAUDE\.md)'; then
    fail "packslip archive must not contain .git or CLAUDE.md"
fi
if tar -tvzf "$pack_dir/mise-tmux.tar.gz" | grep -q '^l'; then
    fail "packslip archive must not contain symlinks"
fi
tar -xzf "$pack_dir/mise-tmux.tar.gz" -C "$pack_unpack"
[[ -f "$pack_unpack/metadata.lua" && ! -e "$pack_unpack/.git" ]] || fail "unpacked packslip tree is invalid"
MISE_DATA_DIR="$pack_data" mise plugins link --force tmux "$pack_unpack"
out_pack="$(MISE_DATA_DIR="$pack_data" mise exec tmux@3.8 -- tmux -V)"
[[ "$out_pack" == "tmux 3.8" ]] || fail "unpacked packslip expected tmux 3.8, got '$out_pack'"
pass "packslip archive layout and standalone install verified"

step "12b. Direct vfox:file:// committed-repository install"
if git -C "$REPO_ROOT" rev-parse --verify HEAD >/dev/null 2>&1; then
    vfox_data="$WORK_ROOT/vfox-data"
    mkdir -p "$vfox_data"
    out_vfox="$(MISE_DATA_DIR="$vfox_data" MISE_EXPERIMENTAL=1 mise exec "vfox:file://$REPO_ROOT@3.8" -- tmux -V)"
    [[ "$out_vfox" == "tmux 3.8" ]] || fail "vfox:file:// expected tmux 3.8, got '$out_vfox'"
    pass "direct vfox:file:// committed-repository install verified"
else
    skip "vfox:file:// check (repository has no git HEAD yet)"
fi

step "13. Negative controls (must fail with actionable errors)"
proj_neg="$WORK_ROOT/proj-neg"
mkdir -p "$proj_neg"

cat >"$proj_neg/mise.toml" <<'EOF'
[tools.tmux]
version = "3.8-bad-prefix"
base = "3.8"
configure_args = ["-prefix=/tmp/evil"]
EOF
if (cd "$proj_neg" && mise lock --platform linux-x64 2>"$WORK_ROOT/err1.txt"); then
    fail "-prefix in configure_args should have been rejected in PreInstall"
fi
assert_contains "$(cat "$WORK_ROOT/err1.txt")" "--prefix" "rejected -prefix message"

cat >"$proj_neg/mise.toml" <<'EOF'
[tools.tmux]
version = "3.8-remote-patch"
base = "3.8"
patches = ["https://example.invalid/unverified.patch"]
EOF
if (cd "$proj_neg" && mise lock --platform linux-x64 2>"$WORK_ROOT/err1b.txt"); then
    fail "remote URL patch should have been rejected in PreInstall"
fi
assert_contains "$(cat "$WORK_ROOT/err1b.txt")" "local file" "rejected remote patch message"

if [[ "$FAST_MODE" -eq 0 ]]; then
    cat >"$proj_neg/mise.toml" <<'EOF'
[tools.tmux]
version = "3.8-missing-patch"
base = "3.8"
patches = ["./does-not-exist.patch"]
EOF
    if (cd "$proj_neg" && mise install 2>"$WORK_ROOT/err2.txt"); then
        fail "missing patch should have failed"
    fi
    assert_contains "$(cat "$WORK_ROOT/err2.txt")" "patch file not found" "missing patch error"

    printf 'not a valid diff\n' >"$proj_neg/bad.patch"
    cat >"$proj_neg/mise.toml" <<'EOF'
[tools.tmux]
version = "3.8-bad-patch"
base = "3.8"
patches = ["./bad.patch"]
EOF
    if (cd "$proj_neg" && mise install 2>"$WORK_ROOT/err2b.txt"); then
        fail "malformed patch should have failed"
    fi
    assert_contains "$(cat "$WORK_ROOT/err2b.txt")" "patch failed" "malformed patch error"
fi

cat >"$proj_neg/mise.toml" <<'EOF'
[tools.tmux]
version = "3.8-unknown-name"
EOF
if (cd "$proj_neg" && mise install 2>"$WORK_ROOT/err3.txt"); then
    fail "unbacked custom name should have failed"
fi
assert_contains "$(cat "$WORK_ROOT/err3.txt")" "unknown tmux version" "unknown version error"

cat >"$proj_neg/mise.toml" <<'EOF'
[tools]
tmux = "3.8"
EOF
if (cd "$proj_neg" && mise lock --platform windows-x64 2>"$WORK_ROOT/err4.txt"); then
    fail "windows-x64 lock should have failed"
fi
assert_contains "$(cat "$WORK_ROOT/err4.txt")" "unsupported OS" "windows error"

cat >"$proj_neg/mise.toml" <<'EOF'
[tools.tmux]
version = "bad-repo"
repo = "ext::sh -c id"
git_ref = "master"
EOF
if (cd "$proj_neg" && mise install 2>"$WORK_ROOT/err4b.txt"); then
    fail "git remote helper repo should have been rejected"
fi
assert_contains "$(cat "$WORK_ROOT/err4b.txt")" "remote helper syntax" "rejected ext:: repo"

if [[ -n "${disp_repo:-}" ]]; then
    cat >"$proj_neg/mise.toml" <<EOF
[tools.tmux]
version = "rev:0000000000000000000000000000000000000000"
repo = "$disp_repo"
EOF
    if (cd "$proj_neg" && mise install 2>"$WORK_ROOT/err5.txt"); then
        fail "nonexistent git ref should have failed"
    fi
    assert_contains "$(cat "$WORK_ROOT/err5.txt")" "failed to checkout git ref" "bad git ref error"

    cat >"$proj_neg/mise.toml" <<EOF
[tools.tmux]
version = "local-bad-ref"
source = "$disp_repo"
git_ref = "nonexistent-ref-xyz"
EOF
    if (cd "$proj_neg" && mise install 2>"$WORK_ROOT/err6.txt"); then
        fail "nonexistent local source ref should have failed"
    fi
    assert_contains "$(cat "$WORK_ROOT/err6.txt")" "failed to export ref" "bad local ref error"
fi

pass "all negative controls failed with actionable errors"

if [[ "$FAST_MODE" -eq 1 ]]; then
    printf '\nALL FAST INTEGRATION CHECKS PASSED (%d passed, %d skipped)\n' "$pass_count" "$skip_count"
else
    printf '\nALL INTEGRATION CHECKS PASSED (%d passed, %d skipped)\n' "$pass_count" "$skip_count"
fi
