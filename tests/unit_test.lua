-- Offline Lua 5.1 unit tests for mise-tmux.
package.path = "lib/?.lua;?.lua;" .. package.path

local releases = require("releases")
local build = require("build")

local passed = 0
local failed = 0

---@param name string
---@param fn fun()
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        io.write("PASS  " .. name .. "\n")
    else
        failed = failed + 1
        io.stderr:write("FAIL  " .. name .. ": " .. tostring(err) .. "\n")
    end
end

---@param actual any
---@param expected any
---@param msg? string
local function assert_eq(actual, expected, msg)
    if actual ~= expected then
        error(
            (msg and (msg .. ": ") or "")
                .. "expected "
                .. tostring(expected)
                .. ", got "
                .. tostring(actual),
            2
        )
    end
end

---@param fn fun()
---@param pattern string
local function assert_err(fn, pattern)
    local ok, err = pcall(fn)
    if ok then
        error("expected error matching '" .. pattern .. "', but succeeded", 2)
    end
    if not tostring(err):find(pattern) then
        error("error '" .. tostring(err) .. "' did not match '" .. pattern .. "'", 2)
    end
end

---@param mods table<string, any>
---@param fn fun()
local function with_mocks(mods, fn)
    local saved_mods = {}
    local saved_plugin = PLUGIN
    local saved_runtime = RUNTIME
    for k, v in pairs(mods) do
        saved_mods[k] = package.loaded[k]
        package.loaded[k] = v
    end
    local ok, err = pcall(fn)
    for k in pairs(mods) do
        package.loaded[k] = saved_mods[k]
    end
    PLUGIN = saved_plugin
    RUNTIME = saved_runtime
    if not ok then
        error(err, 0)
    end
end

---@param version string
---@return PinnedRelease
local function find_pinned(version)
    for _, item in ipairs(releases.PINNED) do
        if item.version == version then
            return item
        end
    end
    error("pinned release not found: " .. version)
end

local LINUX_ARM64 = { osType = "linux", archType = "arm64", version = "0.6.0", pluginDirPath = "." }
local LINUX_AMD64 = { osType = "linux", archType = "amd64", version = "0.6.0", pluginDirPath = "." }
local DARWIN_ARM64 =
    { osType = "darwin", archType = "arm64", version = "0.6.0", pluginDirPath = "." }
local DARWIN_AMD64 =
    { osType = "darwin", archType = "amd64", version = "0.6.0", pluginDirPath = "." }
local WINDOWS_AMD64 =
    { osType = "windows", archType = "amd64", version = "0.6.0", pluginDirPath = "." }

test("platform_target maps all four supported targets", function()
    assert_eq(releases.platform_target(LINUX_AMD64), "linux-x86_64")
    assert_eq(releases.platform_target(LINUX_ARM64), "linux-arm64")
    assert_eq(releases.platform_target(DARWIN_AMD64), "macos-x86_64")
    assert_eq(releases.platform_target(DARWIN_ARM64), "macos-arm64")
end)

test("platform_target rejects windows and unknown architectures", function()
    assert_err(function()
        releases.platform_target(WINDOWS_AMD64)
    end, "unsupported OS 'windows'")
    assert_err(function()
        releases.platform_target({
            osType = "linux",
            archType = "riscv64",
            version = "0.6.0",
            pluginDirPath = ".",
        })
    end, "unsupported architecture 'riscv64'")
end)

test("compare_versions orders tmux lettered releases accurately", function()
    assert_eq(releases.compare_versions("3.8", "3.7c"), 1)
    assert_eq(releases.compare_versions("3.7c", "3.7b"), 1)
    assert_eq(releases.compare_versions("3.7a", "3.7"), 1)
    assert_eq(releases.compare_versions("3.10", "3.8"), 1)
    assert_eq(releases.compare_versions("3.3", "3.3a"), -1)
    assert_eq(releases.compare_versions("3.5a", "3.5a"), 0)
end)

test("pinned releases are strictly descending with valid 64-hex SHA-256", function()
    assert(#releases.PINNED >= 16, "expected at least 16 pinned releases")
    for i, item in ipairs(releases.PINNED) do
        assert(
            releases.normalize_sha256(item.tarball_sha256) == item.tarball_sha256,
            "bad tarball sha256 for " .. item.version
        )
        assert(
            item.created_at:match("^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%dZ$"),
            "bad created_at for " .. item.version
        )
        if item.prebuilt then
            local targets = { "linux-x86_64", "linux-arm64", "macos-x86_64", "macos-arm64" }
            for _, target in ipairs(targets) do
                assert(
                    releases.normalize_sha256(item.prebuilt[target]) ~= nil,
                    "missing prebuilt sha256 for " .. item.version .. " " .. target
                )
            end
        end
        if i > 1 then
            assert(
                releases.compare_versions(releases.PINNED[i - 1].version, item.version) > 0,
                "pinned releases out of descending order at " .. item.version
            )
        end
    end
end)

test("bool_option treats string 'false' as false and rejects invalid values", function()
    assert_eq(releases.bool_option(nil, "compile"), false)
    assert_eq(releases.bool_option({ compile = "false" }, "compile"), false)
    assert_eq(releases.bool_option({ compile = false }, "compile"), false)
    assert_eq(releases.bool_option({ compile = "true" }, "compile"), true)
    assert_eq(releases.bool_option({ compile = true }, "compile"), true)
    assert_err(function()
        releases.bool_option({ compile = "yes" }, "compile")
    end, "must be a boolean")
end)

test("normalize_sha256 strips prefix and rejects malformed digests", function()
    local valid = string.rep("a", 64)
    assert_eq(releases.normalize_sha256("sha256:" .. string.rep("A", 64)), valid)
    assert_eq(releases.normalize_sha256(valid), valid)
    assert_eq(releases.normalize_sha256("sha256:short"), nil)
    assert_eq(releases.normalize_sha256(string.rep("z", 64)), nil)
    assert_eq(releases.normalize_sha256(nil), nil)
end)

test("parse_ref parses ref/branch/tag/rev and rejects unsafe refs", function()
    local kind, ref = releases.parse_ref("rev:ce276a1d26271725d8164967cccba4ed11fe2bec")
    assert_eq(kind, "rev")
    assert_eq(ref, "ce276a1d26271725d8164967cccba4ed11fe2bec")

    local bkind, bref = releases.parse_ref("branch:master")
    assert_eq(bkind, "branch")
    assert_eq(bref, "master")

    local none_k, none_v = releases.parse_ref("3.8")
    assert_eq(none_k, nil)
    assert_eq(none_v, nil)

    assert_err(function()
        releases.parse_ref("ref:--upload-pack=evil")
    end, "must not start with")
    assert_err(function()
        releases.parse_ref("ref:+refs/heads/main")
    end, "must not start with")
    assert_err(function()
        releases.parse_ref("ref:^refs/heads/main")
    end, "must not start with")
    assert_err(function()
        releases.parse_ref("ref:foo:bar")
    end, "must not contain ':'")
    assert_err(function()
        releases.parse_ref("ref:foo..bar")
    end, "must not contain '%.%.'")
    assert_err(function()
        releases.parse_ref("ref:foo bar")
    end, "must not contain whitespace")
end)

test("resolve_plan routes pinned prebuilt offline across all four targets", function()
    local called = false
    local no_net = function()
        called = true
        error("unexpected network call")
    end
    for _, rt in ipairs({ LINUX_AMD64, LINUX_ARM64, DARWIN_AMD64, DARWIN_ARM64 }) do
        local plan = releases.resolve_plan("3.8", {}, rt, no_net)
        assert_eq(plan.mode, "prebuilt")
        assert_eq(plan.version, "3.8")
        assert_eq(plan.release, "3.8")
        assert(plan.url and plan.url:find("tmux/tmux%-builds/releases/download/v3%.8/"), plan.url)
        assert(releases.normalize_sha256(plan.sha256) ~= nil)
    end
    assert_eq(called, false)
end)

test("resolve_plan routes 3.7 and 3.5a to pinned source tarballs offline", function()
    local no_net = function()
        error("unexpected network call")
    end
    for _, ver in ipairs({ "3.7", "3.5a", "3.0a" }) do
        local plan = releases.resolve_plan(ver, {}, LINUX_ARM64, no_net)
        assert_eq(plan.mode, "tarball")
        assert_eq(plan.release, ver)
        assert_eq(
            plan.url,
            "https://github.com/tmux/tmux/releases/download/" .. ver .. "/tmux-" .. ver .. ".tar.gz"
        )
        assert_eq(plan.sha256, find_pinned(ver).tarball_sha256)
    end
end)

test("resolve_plan routes compile=true, patches, and base custom names to tarball", function()
    local no_net = function()
        error("unexpected network call")
    end

    local p1 = releases.resolve_plan("3.8", { compile = "true" }, LINUX_ARM64, no_net)
    assert_eq(p1.mode, "tarball")
    assert_eq(p1.release, "3.8")

    local p2 = releases.resolve_plan(
        "3.8",
        { compile = "false", configure_args = { "--disable-utf8proc" } },
        LINUX_ARM64,
        no_net
    )
    assert_eq(p2.mode, "tarball")

    local p3 = releases.resolve_plan(
        "3.8-patched",
        { base = "3.8", patches = { "./fix.patch" } },
        LINUX_ARM64,
        no_net
    )
    assert_eq(p3.mode, "tarball")
    assert_eq(p3.version, "3.8-patched")
    assert_eq(p3.release, "3.8")
    assert_eq(p3.sha256, find_pinned("3.8").tarball_sha256)
end)

test(
    "resolve_plan validates configure_args, repo, patches, and list tables in PreInstall",
    function()
        local no_net = function()
            error("unexpected network call")
        end

        for _, bad in ipairs({
            "--prefix=/tmp/evil",
            "--prefix",
            "-prefix=/tmp/evil",
            "-prefix",
            "--pre=/tmp/evil",
            "--pref=/tmp/evil",
            "--prefi=/tmp/evil",
            "--exec-prefix=/tmp/evil",
            "--bindir=/tmp/evil",
            "--sbindir=/tmp/evil",
            "--mandir=/tmp/evil",
            "--datadir=/tmp/evil",
            "--datarootdir=/tmp/evil",
        }) do
            assert_err(function()
                releases.resolve_plan("3.8", { configure_args = { bad } }, LINUX_ARM64, no_net)
            end, "must not override install directory")
        end

        assert_err(function()
            releases.resolve_plan(
                "3.8",
                { configure_args = { "--enable-sixel\nrm -rf /" } },
                LINUX_ARM64,
                no_net
            )
        end, "NUL or newline")

        assert_err(function()
            releases.resolve_plan("3.8", { patches = { path = "a.patch" } }, LINUX_ARM64, no_net)
        end, "must be an array of strings, not a table")

        assert_err(function()
            releases.resolve_plan("wip", { source = "/bad\npath" }, LINUX_ARM64, no_net)
        end, "option 'source'")

        assert_err(function()
            releases.resolve_plan(
                "3.8",
                { patches = { "https://example.invalid/fix.patch" } },
                LINUX_ARM64,
                no_net
            )
        end, "local file paths only")

        assert_err(function()
            releases.resolve_plan(
                "wip",
                { source = "https://github.com/tmux/tmux.git" },
                LINUX_ARM64,
                no_net
            )
        end, "local file paths only")

        assert_err(function()
            releases.resolve_plan(
                "fork",
                { repo = "ext::sh -c id", git_ref = "master" },
                LINUX_ARM64,
                no_net
            )
        end, "remote helper syntax")

        assert_err(function()
            releases.resolve_plan(
                "fork",
                { repo = "custom_helper::evil", git_ref = "master" },
                LINUX_ARM64,
                no_net
            )
        end, "remote helper syntax")

        assert_err(function()
            releases.resolve_plan(
                "fork",
                { repo = "-u=evil", git_ref = "master" },
                LINUX_ARM64,
                no_net
            )
        end, "must not start with '%-'")
    end
)

test("resolve_plan handles preview with dated filename and JSON null sentinel", function()
    local NULL = {}
    local preview_sha = string.rep("b", 64)
    local fetcher = function(url)
        assert(url:find("tmux%-builds/releases/tags/preview"))
        return {
            tag_name = "preview",
            assets = {
                {
                    name = "LICENSES.tar.gz",
                    browser_download_url = "https://example.test/LICENSES.tar.gz",
                    digest = NULL,
                },
                {
                    name = "tmux-20261129-a228d95d-linux-arm64.tar.gz",
                    browser_download_url = "https://example.test/"
                        .. "tmux-20261129-a228d95d-linux-arm64.tar.gz",
                    digest = "sha256:" .. preview_sha,
                },
            },
        },
            NULL
    end
    local plan = releases.resolve_plan("preview", {}, LINUX_ARM64, fetcher)
    assert_eq(plan.mode, "prebuilt")
    assert_eq(plan.sha256, preview_sha)

    assert_err(function()
        releases.resolve_plan("preview", {}, LINUX_ARM64, function()
            return {
                tag_name = "preview",
                assets = {
                    {
                        name = "tmux-20261129-a228d95d-linux-arm64.tar.gz",
                        browser_download_url = "https://example.test/preview.tar.gz",
                        digest = NULL,
                    },
                },
            },
                NULL
        end)
    end, "missing or invalid SHA%-256")
end)

test("resolve_plan handles 3.9 exact prebuilt match, HTTPS check, and digest failure", function()
    local NULL = {}
    local pre_sha = string.rep("c", 64)
    local src_sha = string.rep("d", 64)

    -- Exact release match ignores suffix-matching non-exact debug archive and HTTP URLs.
    local plan_pre = releases.resolve_plan("3.9", {}, DARWIN_ARM64, function(url)
        if url:find("tmux%-builds/releases/tags/v3%.9") then
            return {
                assets = {
                    {
                        name = "tmux-3.9-debug-macos-arm64.tar.gz",
                        browser_download_url = "https://example.test/debug.tar.gz",
                        digest = "sha256:" .. string.rep("1", 64),
                    },
                    {
                        name = "tmux-3.9-macos-arm64.tar.gz",
                        browser_download_url = "https://example.test/tmux-3.9-macos-arm64.tar.gz",
                        digest = "sha256:" .. pre_sha,
                    },
                },
            },
                NULL
        end
        error("unexpected url: " .. url)
    end)
    assert_eq(plan_pre.mode, "prebuilt")
    assert_eq(plan_pre.sha256, pre_sha)

    -- Unverified prebuilt digest falls back to verified source tarball.
    local plan_src = releases.resolve_plan("3.9", {}, DARWIN_ARM64, function(url, allow_missing)
        if url:find("tmux%-builds") then
            assert_eq(allow_missing, true)
            return {
                assets = {
                    {
                        name = "tmux-3.9-macos-arm64.tar.gz",
                        browser_download_url = "https://example.test/tmux-3.9-macos-arm64.tar.gz",
                        digest = NULL,
                    },
                },
            },
                NULL
        end
        return {
            assets = {
                {
                    name = "tmux-3.9.tar.gz",
                    browser_download_url = "https://example.test/tmux-3.9.tar.gz",
                    digest = "sha256:" .. src_sha,
                },
            },
        },
            NULL
    end)
    assert_eq(plan_src.mode, "tarball")
    assert_eq(plan_src.sha256, src_sha)

    -- Missing tarball digest must fail closed with git tag hint.
    assert_err(function()
        releases.resolve_plan("3.9", {}, DARWIN_ARM64, function(url)
            if url:find("tmux%-builds") then
                return nil, NULL
            end
            return {
                assets = {
                    {
                        name = "tmux-3.9.tar.gz",
                        browser_download_url = "https://example.test/tmux-3.9.tar.gz",
                        digest = NULL,
                    },
                },
            },
                NULL
        end)
    end, "use tag:3%.9")

    -- Non-HTTPS download URL must be ignored.
    assert_err(function()
        releases.resolve_plan("3.9", {}, DARWIN_ARM64, function(url)
            if url:find("tmux%-builds") then
                return nil, NULL
            end
            return {
                assets = {
                    {
                        name = "tmux-3.9.tar.gz",
                        browser_download_url = "http://insecure.example/tmux-3.9.tar.gz",
                        digest = "sha256:" .. src_sha,
                    },
                },
            },
                NULL
        end)
    end, "not found on tmux/tmux")
end)

test("resolve_plan routes git refs, forks, and local source without URL", function()
    local no_net = function()
        error("unexpected network call")
    end

    local p_git = releases.resolve_plan("rev:abcdef1234567890", {}, LINUX_ARM64, no_net)
    assert_eq(p_git.mode, "git")
    assert_eq(p_git.url, nil)
    assert_eq(p_git.repo, releases.TMUX_REPO)
    assert_eq(p_git.ref, "abcdef1234567890")
    assert_eq(p_git.ref_kind, "rev")

    local p_pr =
        releases.resolve_plan("pr-4559", { git_ref = "refs/pull/4559/head" }, LINUX_ARM64, no_net)
    assert_eq(p_pr.mode, "git")
    assert_eq(p_pr.ref, "refs/pull/4559/head")

    local p_local = releases.resolve_plan("wip", { source = "../tmux" }, LINUX_ARM64, no_net)
    assert_eq(p_local.mode, "local")
    assert_eq(p_local.source, "../tmux")
    assert_eq(p_local.url, nil)
end)

test("resolve_plan rejects conflicting options and reports invalid base accurately", function()
    local no_net = function()
        error("unexpected network call")
    end
    assert_err(function()
        releases.resolve_plan(
            "x",
            { source = "/a", repo = "https://example.test/x.git" },
            LINUX_ARM64,
            no_net
        )
    end, "mutually exclusive")
    assert_err(function()
        releases.resolve_plan("x", { base = "3.8", git_ref = "master" }, LINUX_ARM64, no_net)
    end, "cannot be combined")
    assert_err(function()
        releases.resolve_plan("ref:master", { git_ref = "other" }, LINUX_ARM64, no_net)
    end, "cannot combine version ref")
    assert_err(function()
        releases.resolve_plan("preview", { compile = "true" }, LINUX_ARM64, no_net)
    end, "cannot compile 'preview'")
    assert_err(function()
        releases.resolve_plan("3.8-custom", { base = "bogus" }, LINUX_ARM64, no_net)
    end, "unknown base tmux version 'bogus'")
    assert_err(function()
        releases.resolve_plan("3.8-custom", {}, LINUX_ARM64, no_net)
    end, "unknown tmux version '3%.8%-custom'")
end)

test("list_available fetches tags/preview directly and omits unverified preview", function()
    local NULL = {}
    local preview_sha = string.rep("e", 64)
    local seen_preview_tag_url = false
    local fetcher = function(url)
        if url:find("tmux%-builds/releases/tags/preview") then
            seen_preview_tag_url = true
            return {
                tag_name = "preview",
                assets = {
                    {
                        name = "tmux-20261201-deadbeef-linux-arm64.tar.gz",
                        browser_download_url = "https://example.test/p.tar.gz",
                        digest = "sha256:" .. preview_sha,
                    },
                },
            },
                NULL
        end
        return {
            {
                tag_name = "3.9",
                published_at = "2027-01-01T00:00:00Z",
                draft = false,
                prerelease = false,
            },
            {
                tag_name = "3.10",
                published_at = "2027-06-01T00:00:00Z",
                draft = false,
                prerelease = false,
            },
            {
                tag_name = "3.11-rc1",
                published_at = "2027-07-01T00:00:00Z",
                draft = false,
                prerelease = true,
            },
            {
                tag_name = "3.8",
                published_at = "2026-09-09T12:55:58Z",
                draft = false,
                prerelease = false,
            },
        },
            NULL
    end

    local versions = releases.list_available(LINUX_ARM64, fetcher)
    assert_eq(seen_preview_tag_url, true)
    assert_eq(versions[1].version, "preview")
    assert_eq(versions[1].rolling, true)
    assert_eq(versions[1].checksum, preview_sha)
    assert_eq(versions[2].version, "3.10")
    assert_eq(versions[3].version, "3.9")
    assert_eq(versions[4].version, "3.8")
    assert_eq(versions[#versions].version, "3.0a")

    -- Omit preview when asset lacks SHA-256 digest.
    local no_sha_versions = releases.list_available(LINUX_ARM64, function(url)
        if url:find("tags/preview") then
            return {
                tag_name = "preview",
                assets = {
                    {
                        name = "tmux-20261201-deadbeef-linux-arm64.tar.gz",
                        browser_download_url = "https://example.test/p.tar.gz",
                        digest = NULL,
                    },
                },
            },
                NULL
        end
        return nil, NULL
    end)
    assert_eq(no_sha_versions[1].version, "3.8")

    -- Unsupported platform skips preview API call entirely.
    local fetched_preview_on_win = false
    releases.list_available(WINDOWS_AMD64, function(url)
        if url:find("tags/preview") then
            fetched_preview_on_win = true
        end
        return nil, NULL
    end)
    assert_eq(fetched_preview_on_win, false)
end)

test("list_available falls back to pinned releases when offline", function()
    local versions = releases.list_available(LINUX_ARM64, function()
        return nil, nil
    end)
    assert_eq(versions[1].version, "3.8")
    assert_eq(versions[#versions].version, "3.0a")
end)

test("resolve_post_plan classifies prebuilt, tarball, and malformed preview offline", function()
    local join = function(a, b, c)
        return c and (a .. "/" .. b .. "/" .. c) or (a .. "/" .. b)
    end
    local p1 = releases.resolve_post_plan("3.8", {}, "/install", {
        join_path = join,
        exists = function(p)
            return p == "/install/tmux"
        end,
    })
    assert_eq(p1.mode, "prebuilt")
    assert_eq(p1.release, "3.8")

    local p2 = releases.resolve_post_plan("3.5a", {}, "/install", {
        join_path = join,
        exists = function(p)
            return p == "/install/configure"
        end,
    })
    assert_eq(p2.mode, "tarball")
    assert_eq(p2.release, "3.5a")

    -- Malformed/empty preview archive must route to prebuilt (not source build).
    local p3 = releases.resolve_post_plan("preview", {}, "/install", {
        join_path = join,
        exists = function()
            return false
        end,
    })
    assert_eq(p3.mode, "prebuilt")
    assert_eq(p3.release, nil)
end)

test("shell_quote safely escapes special characters and rejects NUL", function()
    assert_eq(build.shell_quote("plain"), "'plain'")
    assert_eq(build.shell_quote("a b"), "'a b'")
    assert_eq(build.shell_quote("it's $(rm -rf /) `id`;"), "'it'\\''s $(rm -rf /) `id`;'")
    assert_err(function()
        build.shell_quote("bad\0byte")
    end, "NUL bytes")
end)

test("darwin_configure_flags handles utf8proc, jemalloc, asan, and pre-3.4 tmux", function()
    local cfg_38 = "  LIBUTF8PROC --enable-utf8proc  --enable-jemalloc  "
    local cfg_35 = "  LIBUTF8PROC --enable-utf8proc  "
    local cfg_33 = "  --enable-utf8proc  must give --enable-utf8proc or --disable-utf8proc  "
    local cfg_32 = "  --enable-utf8proc  --enable-static  "

    local f1 = build.darwin_configure_flags({}, cfg_38, false, false)
    assert_eq(#f1, 2)
    assert_eq(f1[1], "--disable-utf8proc")
    assert_eq(f1[2], "--disable-jemalloc")

    local f2 = build.darwin_configure_flags({}, cfg_38, true, true)
    assert_eq(#f2, 2)
    assert_eq(f2[1], "--enable-utf8proc")
    assert_eq(f2[2], "--enable-jemalloc")

    local f3 = build.darwin_configure_flags({ "-enable-asan" }, cfg_38, true, true)
    assert_eq(#f3, 2)
    assert_eq(f3[1], "--enable-utf8proc")
    assert_eq(f3[2], "--disable-jemalloc")

    local f4 = build.darwin_configure_flags({ "-disable-utf8proc" }, cfg_38, true, false)
    assert_eq(#f4, 1)
    assert_eq(f4[1], "--disable-jemalloc")

    local f5 = build.darwin_configure_flags({}, cfg_35, false, false)
    assert_eq(#f5, 1)
    assert_eq(f5[1], "--disable-utf8proc")

    -- 3.3/3.3a requires an explicit utf8proc flag even without LIBUTF8PROC.
    local f6 = build.darwin_configure_flags({}, cfg_33, true, false)
    assert_eq(#f6, 1)
    assert_eq(f6[1], "--enable-utf8proc")

    local f7 = build.darwin_configure_flags({}, cfg_33, false, false)
    assert_eq(#f7, 1)
    assert_eq(f7[1], "--disable-utf8proc")

    -- 3.0a-3.2a have --enable-utf8proc without requiring it on macOS.
    local f8 = build.darwin_configure_flags({}, cfg_32, true, false)
    assert_eq(#f8, 0)
end)

test("resolve_user_path handles absolute, tilde, and MISE_CONFIG_ROOT/PROJECT_ROOT/PWD", function()
    with_mocks({
        file = {
            join_path = function(a, b)
                return a .. "/" .. b
            end,
        },
    }, function()
        assert_eq(
            build.resolve_user_path("/abs/fix.patch", "patches", function()
                return nil
            end),
            "/abs/fix.patch"
        )
        assert_eq(
            build.resolve_user_path("~/patches/fix.patch", "patches", function(k)
                return k == "HOME" and "/home/tester" or nil
            end),
            "/home/tester/patches/fix.patch"
        )
        assert_err(function()
            build.resolve_user_path("~/tmux", "source", function()
                return nil
            end)
        end, "option 'source' uses '~/'")
        assert_eq(
            build.resolve_user_path("./patches/a.patch", "patches", function(k)
                return k == "MISE_CONFIG_ROOT" and "/proj/cfg" or nil
            end),
            "/proj/cfg/./patches/a.patch"
        )
        assert_eq(
            build.resolve_user_path("patches/b.patch", "patches", function(k)
                return k == "MISE_PROJECT_ROOT" and "/proj/root" or nil
            end),
            "/proj/root/patches/b.patch"
        )
        assert_eq(
            build.resolve_user_path("./patches/c.patch", "patches", function(k)
                return k == "PWD" and "/proj/cwd" or nil
            end),
            "/proj/cwd/./patches/c.patch"
        )
        assert_err(function()
            build.resolve_user_path("./fix.patch", "patches", function()
                return nil
            end)
        end, "option 'patches'")
    end)
end)

test("normalize_prebuilt moves root binary and rejects symlinks before chmod", function()
    local chmod_calls = 0
    ---@type { from: string, to: string }?
    local moved = nil
    local stats = {}

    with_mocks({
        cmd = {
            exec = function(c)
                if c:find("chmod 0755") then
                    chmod_calls = chmod_calls + 1
                end
                return ""
            end,
        },
        file = {
            join_path = function(a, b)
                return a .. "/" .. b
            end,
            stat = function(p)
                return stats[p]
            end,
            mkdir = function() end,
            move = function(from, to)
                moved = { from = from, to = to }
            end,
        },
    }, function()
        -- Regular root ./tmux is moved and chmodded.
        stats =
            { ["/root/tmux"] = { is_file = true, is_dir = false, is_symlink = false, size = 10 } }
        build.normalize_prebuilt("/root")
        assert(moved ~= nil, "expected file.move to be called")
        assert_eq(moved.from, "/root/tmux")
        assert_eq(moved.to, "/root/bin/tmux")
        assert_eq(chmod_calls, 1)

        -- Symlink bin/tmux must fail BEFORE chmod runs.
        chmod_calls = 0
        stats = {
            ["/root/bin"] = { is_file = false, is_dir = true, is_symlink = false, size = 0 },
            ["/root/bin/tmux"] = { is_file = false, is_dir = false, is_symlink = true, size = 5 },
        }
        assert_err(function()
            build.normalize_prebuilt("/root")
        end, "expected regular file 'bin/tmux'")
        assert_eq(chmod_calls, 0)

        -- Symlink bin directory must fail before mkdir/move/chmod.
        stats = {
            ["/root/bin"] = { is_file = false, is_dir = false, is_symlink = true, size = 5 },
            ["/root/tmux"] = { is_file = true, is_dir = false, is_symlink = false, size = 10 },
        }
        assert_err(function()
            build.normalize_prebuilt("/root")
        end, "expected regular directory 'bin'")
        assert_eq(chmod_calls, 0)
    end)
end)

test("verify_install checks regular file, tmux -V, and isolated daemon smoke probe", function()
    local ran = {}
    local probe_should_fail = false
    local binary_stat = { is_file = true, is_dir = false, is_symlink = false, size = 10 }

    with_mocks({
        cmd = {
            exec = function(c)
                table.insert(ran, c)
                if c:find("mktemp %-d") then
                    return "/tmp/mt.abc123\n"
                end
                if c:find(" %-V$") then
                    return "tmux 3.8\n"
                end
                if c:find("new%-session") then
                    if probe_should_fail then
                        error("socket permission denied")
                    end
                    return "3.8\n"
                end
                return ""
            end,
        },
        file = {
            join_path = function(a, b, c)
                return c and (a .. "/" .. b .. "/" .. c) or (a .. "/" .. b)
            end,
            stat = function()
                return binary_stat
            end,
            remove = function() end,
        },
    }, function()
        local plan = {
            mode = "prebuilt",
            version = "3.8",
            release = "3.8",
            patches = {},
            configure_args = {},
            bundle_libevent = false,
            skip_smoke_test = false,
        }
        build.verify_install("/inst", plan)
        assert(ran[3] and ran[3]:find("SHELL=/bin/sh"), "expected SHELL=/bin/sh in probe")
        assert(ran[3] and ran[3]:find("probe sleep 10"), "expected direct argv sleep 10")
        assert(ran[4] and ran[4]:find("kill%-server"), "expected kill-server cleanup")

        probe_should_fail = true
        assert_err(function()
            build.verify_install("/inst", plan)
        end, "skip_smoke_test = true")

        -- skip_smoke_test skips the daemon probe.
        plan.skip_smoke_test = true
        build.verify_install("/inst", plan)

        -- Symlink binary is rejected.
        binary_stat = { is_file = false, is_dir = false, is_symlink = true, size = 5 }
        assert_err(function()
            build.verify_install("/inst", plan)
        end, "missing or is a symlink")
    end)
end)

test("hooks/parse_legacy_file handles BOM, inline comments, and blank lines", function()
    local samples = {
        ["/p1"] = "\n# comment\n  3.8 # pinned release  \n3.7\n",
        ["/p2"] = "# only comments\n\n",
        ["/p3"] = "\239\187\191ref:master\r\n",
    }
    with_mocks({
        file = {
            read = function(p)
                return samples[p]
            end,
        },
    }, function()
        local function legacy_ctx(filepath)
            return {
                filename = ".tmux-version",
                filepath = filepath,
                getInstalledVersions = function()
                    return {}
                end,
            }
        end
        PLUGIN = { name = "tmux", version = "0.1.0" }
        dofile("hooks/parse_legacy_file.lua")
        assert_eq(PLUGIN:ParseLegacyFile(legacy_ctx("/p1")).version, "3.8")
        assert_eq(PLUGIN:ParseLegacyFile(legacy_ctx("/p2")).version, nil)
        assert_eq(PLUGIN:ParseLegacyFile(legacy_ctx("/p3")).version, "ref:master")
    end)
end)

test("hooks/env_keys registers watch_files, ignores tmux dir, and supports root binary", function()
    local existing = {}
    local stats = {}
    ---@type string[]?
    local watched = nil
    with_mocks({
        file = {
            join_path = function(a, b)
                return a .. "/" .. b
            end,
            exists = function(p)
                return existing[p] == true
            end,
            stat = function(p)
                return stats[p]
            end,
        },
        ["mise.cache"] = {
            watch_files = function(paths)
                watched = paths
            end,
        },
    }, function()
        PLUGIN = { name = "tmux", version = "0.1.0" }
        dofile("hooks/env_keys.lua")

        local function env_ctx(path, version)
            local sdk = { name = "tmux", version = version, path = path }
            return { path = path, version = version, main = sdk, sdkInfo = { tmux = sdk } }
        end

        existing = { ["/inst/bin/tmux"] = true }
        stats = {
            ["/inst/bin/tmux"] = { is_file = true, is_dir = false, is_symlink = false, size = 1 },
        }
        local r1 = PLUGIN:EnvKeys(env_ctx("/inst", "3.8"))
        assert_eq(r1[1].key, "PATH")
        assert_eq(r1[1].value, "/inst/bin")
        assert(watched ~= nil, "expected watch_files to be called")
        assert_eq(watched[1], "/inst/bin/tmux")
        assert_eq(watched[2], "/inst/tmux")

        -- Uninstalled checkout with ./tmux binary at root.
        existing = { ["/checkout/tmux"] = true }
        stats = {
            ["/checkout/tmux"] = { is_file = true, is_dir = false, is_symlink = false, size = 1 },
        }
        local r2 = PLUGIN:EnvKeys(env_ctx("/checkout", "path:/checkout"))
        assert_eq(r2[1].value, "/checkout")

        -- Directory named ./tmux must not match as a binary.
        existing = { ["/dircheck/tmux"] = true }
        stats = {
            ["/dircheck/tmux"] = { is_file = false, is_dir = true, is_symlink = false, size = 0 },
        }
        local r3 = PLUGIN:EnvKeys(env_ctx("/dircheck", "path:/dircheck"))
        assert_eq(r3[1].value, "/dircheck/bin")
    end)
end)

test("hooks/available, pre_install, and post_install wire cleanly", function()
    local normalized = nil
    ---@type { root: string, mode: string }?
    local verified = nil
    with_mocks({
        http = {
            try_get = function()
                return nil, "offline"
            end,
        },
        json = {
            decode = function()
                return {}
            end,
        },
        file = {
            join_path = function(a, b, c)
                return c and (a .. "/" .. b .. "/" .. c) or (a .. "/" .. b)
            end,
            exists = function(p)
                return p == "/root/tmux"
            end,
        },
        build = {
            normalize_prebuilt = function(root)
                normalized = root
            end,
            install_from_source = function()
                error("should not build prebuilt")
            end,
            verify_install = function(root, plan)
                verified = { root = root, mode = plan.mode }
            end,
        },
    }, function()
        RUNTIME = LINUX_ARM64
        PLUGIN = { name = "tmux", version = "0.1.0" }

        dofile("hooks/available.lua")
        local avail = PLUGIN:Available({ args = {} })
        assert_eq(avail[1].version, "3.8")

        dofile("hooks/pre_install.lua")
        local pre = PLUGIN:PreInstall({ version = "3.8", options = {} })
        assert_eq(pre.version, "3.8")
        assert(pre.url and pre.url:find("tmux%-3%.8%-linux%-arm64%.tar%.gz"))
        assert_eq(pre.sha256, find_pinned("3.8").prebuilt["linux-arm64"])

        dofile("hooks/post_install.lua")
        PLUGIN:PostInstall({ rootPath = "/root", runtimeVersion = "3.8", options = {} })
        assert_eq(normalized, "/root")
        assert(verified ~= nil, "expected verify_install to be called")
        assert_eq(verified.root, "/root")
        assert_eq(verified.mode, "prebuilt")
    end)
end)

io.write(string.format("\nSummary: %d passed, %d failed\n", passed, failed))
if failed > 0 then
    os.exit(1)
end
