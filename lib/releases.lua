---@class PinnedRelease
---@field version string
---@field created_at string
---@field tarball_sha256 string
---@field prebuilt? table<string, string>

---@class InstallPlan
---@field mode "prebuilt"|"tarball"|"git"|"local"
---@field version string
---@field release? string
---@field url? string
---@field sha256? string
---@field repo? string
---@field source? string
---@field ref? string
---@field ref_kind? "ref"|"branch"|"tag"|"rev"
---@field patches string[]
---@field configure_args string[]
---@field bundle_libevent boolean
---@field skip_smoke_test boolean

local M = {}

M.TMUX_REPO = "https://github.com/tmux/tmux.git"

local TMUX_RELEASES_API = "https://api.github.com/repos/tmux/tmux/releases?per_page=30"
local TMUX_PREVIEW_API = "https://api.github.com/repos/tmux/tmux-builds/releases/tags/preview"
local TMUX_TARBALL_BASE = "https://github.com/tmux/tmux/releases/download"
local TMUX_BUILDS_BASE = "https://github.com/tmux/tmux-builds/releases/download"

-- Ordered newest-first for hooks/available.lua (mise reverses to oldest-first).
-- Source tarball digests match libtmux/.github/actions/build-tmux/tmux-releases.json.
---@type PinnedRelease[]
M.PINNED = {
    {
        version = "3.8",
        created_at = "2026-09-09T12:55:58Z",
        tarball_sha256 = "e79c699c7e949dccd0a4a125e17b8d1261e311b16979dbc8eb34542f3966d82e",
        prebuilt = {
            ["linux-x86_64"] = "147849ff18b62a8aa3d5d8f75dd07c3f9fdfad529f932236afdec838fc1d15e1",
            ["linux-arm64"] = "f399311b1159705e69839eaf4f6f68c8b8540dc3a8538b87c30dedb9c3c7fc23",
            ["macos-x86_64"] = "e7b92e51d9e9610ce80d1c477da1e6ff6a6398ea6b6b4d4ff7b19cf60f594555",
            ["macos-arm64"] = "ec926bbf28ddf55d0dc7c9791d43e03e251ddab392d763f7fbb38d4b8408d051",
        },
    },
    {
        version = "3.7c",
        created_at = "2026-08-17T12:53:48Z",
        tarball_sha256 = "7c60cae9a0e25288e2e24750aafc9e8800fc7fd4555e447e1b29ee4201cfb3bf",
        prebuilt = {
            ["linux-x86_64"] = "cc56bd1cc873eb6089c615f0496b072385bda8a6d944069f38564a5d49c128aa",
            ["linux-arm64"] = "29dcb978da2a4b0cf6790f9e004865dac239a3ba03bbf776dddacce23d03831b",
            ["macos-x86_64"] = "1c21f9ade964e4a539be05ffe3a4e95854ab76a0a9c4c05d0ffbe7fc6c4d783f",
            ["macos-arm64"] = "0a763dd0380aa980d239509654da1bc7455843706a3c050f6709c8cd2e13d12d",
        },
    },
    {
        version = "3.7b",
        created_at = "2026-07-01T18:58:22Z",
        tarball_sha256 = "87f2e99e3b685973f2ca002ffd6ed7e51a5744f7009daae5a15670b6d532db96",
        prebuilt = {
            ["linux-x86_64"] = "f85e6c1c412750a774eb3f370f33bad05fc726fb8b6a0b174ad6f0b6d954df58",
            ["linux-arm64"] = "b2955782695283fbc3682a2f77d65616f53b986ee3cf3d80618d3b1cb95b91a6",
            ["macos-x86_64"] = "ea90f0d8e8998cf5a3a5921e985685844a13a7c3b5779f36870bd98b7f147fe6",
            ["macos-arm64"] = "ee66dbcd49613eb41dc6b2f3abc5cd39d9135d67b7dfef1fdb180a3dbdc01f1e",
        },
    },
    {
        version = "3.7a",
        created_at = "2026-07-01T06:23:26Z",
        tarball_sha256 = "8ee44ce951182845fd57ad12dd6f27fb677b1afb900e2e84df4798112ed0dbf0",
        prebuilt = {
            ["linux-x86_64"] = "2fd95cf8d76acbb9353be5b388814767802f61a46620b6adc39e9292c60a6efb",
            ["linux-arm64"] = "d7e550d509a08b1b2f06909c51259e1d801172751d250d2036625a08f2e1e271",
            ["macos-x86_64"] = "791a9d856a9d9160586dd23c4ddcd2bb39d3b313f0df60be22aba7d456322579",
            ["macos-arm64"] = "6b5b24f3b4e766480e7c29182e5d825d79bb14852a18f07875563153f06b3f54",
        },
    },
    {
        version = "3.7",
        created_at = "2026-06-26T18:01:19Z",
        tarball_sha256 = "2344f191501b8a73eb71dd6c5fd5dcf8c765f5066f34ab46f04b3013dc7bc1a5",
    },
    {
        version = "3.6b",
        created_at = "2026-05-20T11:23:30Z",
        tarball_sha256 = "390759d25fdba016887ec982b808927e637070fd7d03a8021f8ef3102b9ae3c7",
        prebuilt = {
            ["linux-x86_64"] = "002a6f4fd52212600fa0d72d865dcf328e5b8b6e83c179788144d8587b75677a",
            ["linux-arm64"] = "fd4a2206c5e468dd2ee4e9a65f2d40e0762551965d7fdbe849c494ab14f513e9",
            ["macos-x86_64"] = "073f6e2c2baa7eb5d643563600ee6052ca8619f3ec5a0cfdf99c56397fb72c94",
            ["macos-arm64"] = "88323402bd28d21103239caf009b130086ebf334807de485d4a1e1c7188ee810",
        },
    },
    {
        version = "3.6a",
        created_at = "2025-12-05T05:50:50Z",
        tarball_sha256 = "b6d8d9c76585db8ef5fa00d4931902fa4b8cbe8166f528f44fc403961a3f3759",
        prebuilt = {
            ["linux-x86_64"] = "c0a772a5e6ca8f129b0111d10029a52e02bcbc8352d5a8c0d3de8466a1e59c2e",
            ["linux-arm64"] = "bb5afd9d646df54a7d7c66e198aa22c7d293c7453534f1670f7c540534db8b5e",
            ["macos-x86_64"] = "b9b12eaeba43acf5671acf3857d947525440b544185a8db34ea557199a090251",
            ["macos-arm64"] = "12b5b9f8696e1286897d946649c0a80d0169dd76e018d34476a1fbd34de89a0f",
        },
    },
    {
        version = "3.6",
        created_at = "2025-11-26T08:42:57Z",
        tarball_sha256 = "136db80cfbfba617a103401f52874e7c64927986b65b1b700350b6058ad69607",
    },
    {
        version = "3.5a",
        created_at = "2024-10-05T06:30:51Z",
        tarball_sha256 = "16216bd0877170dfcc64157085ba9013610b12b082548c7c9542cc0103198951",
    },
    {
        version = "3.5",
        created_at = "2024-09-27T08:22:02Z",
        tarball_sha256 = "2fe01942e7e7d93f524a22f2c883822c06bc258a4d61dba4b407353d7081950f",
    },
    {
        version = "3.4",
        created_at = "2024-02-13T10:22:31Z",
        tarball_sha256 = "551ab8dea0bf505c0ad6b7bb35ef567cdde0ccb84357df142c254f35a23e19aa",
    },
    {
        version = "3.3a",
        created_at = "2022-06-09T11:37:28Z",
        tarball_sha256 = "e4fd347843bd0772c4f48d6dde625b0b109b7a380ff15db21e97c11a4dcdf93f",
    },
    {
        version = "3.3",
        created_at = "2022-06-01T07:34:28Z",
        tarball_sha256 = "b2382ac391f6a1c5b93293016cdc9488337d9a04b9d611ae05eac164740351dc",
    },
    {
        version = "3.2a",
        created_at = "2021-06-10T08:34:22Z",
        tarball_sha256 = "551553a4f82beaa8dadc9256800bcc284d7c000081e47aa6ecbb6ff36eacd05f",
    },
    {
        version = "3.1c",
        created_at = "2020-10-30T12:16:36Z",
        tarball_sha256 = "918f7220447bef33a1902d4faff05317afd9db4ae1c9971bef5c787ac6c88386",
    },
    {
        version = "3.0a",
        created_at = "2019-12-01T08:55:42Z",
        tarball_sha256 = "4ad1df28b4afa969e59c08061b45082fdc49ff512f30fc8e43217d7b0e5f8db9",
    },
}

---@type table<string, PinnedRelease>
local PINNED_BY_VERSION = {}
for _, item in ipairs(M.PINNED) do
    PINNED_BY_VERSION[item.version] = item
end

local DISALLOWED_CONFIGURE_FLAGS = {
    ["pre"] = true,
    ["pref"] = true,
    ["prefi"] = true,
    ["prefix"] = true,
    ["exec-prefix"] = true,
    ["bindir"] = true,
    ["sbindir"] = true,
    ["mandir"] = true,
    ["datadir"] = true,
    ["datarootdir"] = true,
}

---@param value string
---@return string
local function trim(value)
    return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

---@param value any
---@param null_sentinel any
---@return boolean
local function is_present(value, null_sentinel)
    return value ~= nil and (null_sentinel == nil or value ~= null_sentinel)
end

---@param runtime RuntimeInfo
---@return string
function M.platform_target(runtime)
    local os_map = { linux = "linux", darwin = "macos" }
    local arch_map = { amd64 = "x86_64", arm64 = "arm64" }
    local os_type = runtime and runtime.osType or ""
    local arch_type = runtime and runtime.archType or ""
    local os_name = os_map[os_type]
    if not os_name then
        error("unsupported OS '" .. tostring(os_type) .. "': tmux requires linux or darwin", 0)
    end
    local arch_name = arch_map[arch_type]
    if not arch_name then
        error(
            "unsupported architecture '" .. tostring(arch_type) .. "': expected amd64 or arm64",
            0
        )
    end
    return os_name .. "-" .. arch_name
end

---@param version string
---@return integer?, integer?, string?
local function parse_release_version(version)
    if type(version) ~= "string" then
        return nil, nil, nil
    end
    local major, minor, suffix = version:match("^(%d+)%.(%d+)([a-z]?)$")
    if not major then
        return nil, nil, nil
    end
    return tonumber(major), tonumber(minor), suffix
end

---@param version string
---@return boolean
local function is_release_version(version)
    local major = parse_release_version(version)
    return major ~= nil
end

---@param a string
---@param b string
---@return integer
function M.compare_versions(a, b)
    local amaj, amin, asuf = parse_release_version(a)
    local bmaj, bmin, bsuf = parse_release_version(b)
    if not amaj or not bmaj then
        if a == b then
            return 0
        end
        return a < b and -1 or 1
    end
    if amaj ~= bmaj then
        return amaj < bmaj and -1 or 1
    end
    if amin ~= bmin then
        return amin < bmin and -1 or 1
    end
    if asuf ~= bsuf then
        return asuf < bsuf and -1 or 1
    end
    return 0
end

---@param ref string
---@return string
local function validate_ref(ref)
    if type(ref) ~= "string" or ref == "" then
        error("git ref must be a non-empty string", 0)
    end
    if ref:match("^[%-%+%^]") then
        error("invalid git ref '" .. ref .. "': must not start with '-', '+', or '^'", 0)
    end
    if ref:find("[%z%c%s]") then
        error(
            "invalid git ref '" .. ref .. "': must not contain whitespace or control characters",
            0
        )
    end
    if ref:find("%.%.") then
        error("invalid git ref '" .. ref .. "': must not contain '..'", 0)
    end
    if ref:find(":", 1, true) then
        error("invalid git ref '" .. ref .. "': must not contain ':'", 0)
    end
    return ref
end

---@param repo string
---@return string
local function validate_repo(repo)
    if type(repo) ~= "string" or repo == "" then
        error("repo must be a non-empty string", 0)
    end
    if repo:sub(1, 1) == "-" then
        error("invalid repo '" .. repo .. "': must not start with '-'", 0)
    end
    if repo:find("[%z\r\n]") then
        error("invalid repo: must not contain NUL or newline characters", 0)
    end
    if repo:match("^[^/]+::") then
        error("invalid repo '" .. repo .. "': git remote helper syntax ('::') is not allowed", 0)
    end
    return repo
end

---@param raw_path string
---@param option_name string
local function validate_path_syntax(raw_path, option_name)
    if type(raw_path) ~= "string" or raw_path == "" then
        error("option '" .. option_name .. "' entries must be non-empty strings", 0)
    end
    if raw_path:find("[%z\r\n]") then
        error("option '" .. option_name .. "' must not contain NUL or newline characters", 0)
    end
    if raw_path:match("^%a[%w+.-]*://") then
        error(
            "option '" .. option_name .. "' accepts local file paths only, not URLs: " .. raw_path,
            0
        )
    end
end

---@param args string[]
---@return string[]
local function validate_configure_args(args)
    local out = {}
    for _, arg in ipairs(args) do
        if type(arg) ~= "string" or arg == "" then
            error("configure_args entries must be non-empty strings", 0)
        end
        if arg:find("[%z\r\n]") then
            error("configure_args must not contain NUL or newline characters", 0)
        end
        if arg:sub(1, 1) == "-" then
            local flag = arg:match("^([^=]+)") or arg
            local stripped = flag:gsub("^%-%-?", "")
            if DISALLOWED_CONFIGURE_FLAGS[stripped] then
                error(
                    "configure_args must not override install directory ('"
                        .. arg
                        .. "'): mise manages --prefix",
                    0
                )
            end
        end
        table.insert(out, arg)
    end
    return out
end

---@param version string
---@return ("ref"|"branch"|"tag"|"rev")?, string?
function M.parse_ref(version)
    if type(version) ~= "string" then
        return nil, nil
    end
    local kind, ref = version:match("^(%a+):(.+)$")
    if kind == "ref" or kind == "branch" or kind == "tag" or kind == "rev" then
        return kind, validate_ref(ref)
    end
    return nil, nil
end

---@param options? table<string, any>
---@param key string
---@return boolean
function M.bool_option(options, key)
    if not options then
        return false
    end
    local value = options[key]
    if value == nil or value == false or value == "false" or value == "" then
        return false
    end
    if value == true or value == "true" then
        return true
    end
    error(
        "option '" .. key .. "' must be a boolean (true or false), got '" .. tostring(value) .. "'",
        0
    )
end

---@param options? table<string, any>
---@param key string
---@return string?
local function string_option(options, key)
    if not options or options[key] == nil then
        return nil
    end
    local value = options[key]
    if type(value) ~= "string" then
        error("option '" .. key .. "' must be a string", 0)
    end
    value = trim(value)
    if value == "" then
        return nil
    end
    return value
end

---@param options? table<string, any>
---@param key string
---@return string[]
local function list_option(options, key)
    if not options or options[key] == nil then
        return {}
    end
    local value = options[key]
    if type(value) == "string" then
        local trimmed = trim(value)
        if trimmed == "" then
            return {}
        end
        return { trimmed }
    end
    if type(value) ~= "table" then
        error("option '" .. key .. "' must be an array of strings", 0)
    end
    local items = {}
    for i, item in ipairs(value) do
        if type(item) ~= "string" then
            error("option '" .. key .. "' entry #" .. tostring(i) .. " must be a string", 0)
        end
        table.insert(items, item)
    end
    local count = #items
    for k in pairs(value) do
        if type(k) ~= "number" or k < 1 or k > count or math.floor(k) ~= k then
            error("option '" .. key .. "' must be an array of strings, not a table", 0)
        end
    end
    return items
end

---@param digest any
---@return string?
function M.normalize_sha256(digest)
    if type(digest) ~= "string" then
        return nil
    end
    local cleaned = trim(digest):lower()
    if cleaned:sub(1, 7) == "sha256:" then
        cleaned = cleaned:sub(8)
    end
    if #cleaned == 64 and cleaned:match("^[0-9a-f]+$") then
        return cleaned
    end
    return nil
end

---@param digest any
---@param label string
---@param hint string
---@return string
local function require_sha256(digest, label, hint)
    local hex = M.normalize_sha256(digest)
    if not hex then
        error("missing or invalid SHA-256 digest for " .. label .. " (" .. hint .. ")", 0)
    end
    return hex
end

---@param url string
---@param allow_missing? boolean
---@return any, any
local function fetch_github_json(url, allow_missing)
    local http = require("http")
    local json = require("json")
    local null_sentinel = json.decode("null")
    local resp, err = http.try_get({
        url = url,
        headers = { ["Accept"] = "application/vnd.github+json" },
    })
    if err ~= nil or resp == nil then
        if allow_missing then
            return nil, null_sentinel
        end
        error("GET " .. url .. " failed: " .. tostring(err), 0)
    end
    if resp.status_code ~= 200 then
        if allow_missing then
            return nil, null_sentinel
        end
        local hint = ""
        if resp.status_code == 403 or resp.status_code == 429 then
            hint = " (GitHub API rate limit; set GITHUB_TOKEN or use a pinned tmux version)"
        end
        error("GET " .. url .. " returned HTTP " .. tostring(resp.status_code) .. hint, 0)
    end
    local ok, data = pcall(json.decode, resp.body)
    if not ok then
        if allow_missing then
            return nil, null_sentinel
        end
        error("decoding JSON from " .. url .. " failed: " .. tostring(data), 0)
    end
    return data, null_sentinel
end

---@param release any
---@param target string
---@param null_sentinel any
---@param release_ver? string
---@return string?, string?
local function find_prebuilt_asset(release, target, null_sentinel, release_ver)
    if
        type(release) ~= "table"
        or not is_present(release.assets, null_sentinel)
        or type(release.assets) ~= "table"
    then
        return nil, nil
    end
    local suffix = "-" .. target .. ".tar.gz"
    local exact = release_ver and ("tmux-" .. release_ver .. suffix) or nil
    for _, asset in ipairs(release.assets) do
        if type(asset) == "table" then
            local name = asset.name
            local url = asset.browser_download_url
            if type(name) == "string" and type(url) == "string" and url:sub(1, 8) == "https://" then
                local matched = exact and (name == exact)
                    or (
                        not exact
                        and name:sub(1, 5) == "tmux-"
                        and name:sub(-#suffix) == suffix
                        and #name > 5 + #suffix
                    )
                if matched then
                    local sha = is_present(asset.digest, null_sentinel)
                            and M.normalize_sha256(asset.digest)
                        or nil
                    return url, sha
                end
            end
        end
    end
    return nil, nil
end

---@param release any
---@param version string
---@param null_sentinel any
---@return string?, string?
local function find_tarball_asset(release, version, null_sentinel)
    if
        type(release) ~= "table"
        or not is_present(release.assets, null_sentinel)
        or type(release.assets) ~= "table"
    then
        return nil, nil
    end
    local expected = "tmux-" .. version .. ".tar.gz"
    for _, asset in ipairs(release.assets) do
        if type(asset) == "table" then
            local url = asset.browser_download_url
            if asset.name == expected and type(url) == "string" and url:sub(1, 8) == "https://" then
                local sha = is_present(asset.digest, null_sentinel)
                        and M.normalize_sha256(asset.digest)
                    or nil
                return url, sha
            end
        end
    end
    return nil, nil
end

--- Build the newest-first version list for hooks/available.lua.
--- Falls back to the pinned table if the GitHub API is unreachable.
---@param runtime RuntimeInfo
---@param fetcher? fun(url: string, allow_missing?: boolean): any, any
---@return AvailableVersion[]
function M.list_available(runtime, fetcher)
    local fetch = fetcher or fetch_github_json
    local ok_target, target = pcall(M.platform_target, runtime)
    local result = {}
    local seen = {}

    if ok_target then
        local preview_rel, preview_null = fetch(TMUX_PREVIEW_API, true)
        local url, sha = find_prebuilt_asset(preview_rel, target, preview_null, nil)
        if url and sha then
            table.insert(result, { version = "preview", rolling = true, checksum = sha })
            seen["preview"] = true
        end
    end

    local newest_pinned = M.PINNED[1].version
    local live_newer = {}
    local upstream, upstream_null = fetch(TMUX_RELEASES_API, true)
    if type(upstream) == "table" then
        for _, rel in ipairs(upstream) do
            if
                type(rel) == "table"
                and not rel.draft
                and not rel.prerelease
                and type(rel.tag_name) == "string"
                and is_release_version(rel.tag_name)
                and not PINNED_BY_VERSION[rel.tag_name]
                and M.compare_versions(rel.tag_name, newest_pinned) > 0
                and not seen[rel.tag_name]
            then
                local created = is_present(rel.published_at, upstream_null)
                        and type(rel.published_at) == "string"
                        and rel.published_at
                    or nil
                table.insert(live_newer, { version = rel.tag_name, created_at = created })
                seen[rel.tag_name] = true
            end
        end
    end
    table.sort(live_newer, function(a, b)
        return M.compare_versions(a.version, b.version) > 0
    end)
    for _, item in ipairs(live_newer) do
        table.insert(result, item)
    end

    for _, item in ipairs(M.PINNED) do
        if not seen[item.version] then
            table.insert(result, { version = item.version, created_at = item.created_at })
            seen[item.version] = true
        end
    end
    return result
end

---@class ParsedOptions
---@field compile boolean
---@field base? string
---@field repo? string
---@field source? string
---@field ref? string
---@field ref_kind? "ref"|"branch"|"tag"|"rev"
---@field patches string[]
---@field configure_args string[]
---@field bundle_libevent boolean
---@field skip_smoke_test boolean
---@field needs_source boolean

---@param version string
---@param options? table<string, any>
---@return ParsedOptions
local function parse_options(version, options)
    local compile = M.bool_option(options, "compile")
    local base = string_option(options, "base")
    local repo = string_option(options, "repo")
    local source = string_option(options, "source")
    local ref_opt = string_option(options, "git_ref")
    local patches = list_option(options, "patches")
    local configure_args = validate_configure_args(list_option(options, "configure_args"))
    local bundle_libevent = M.bool_option(options, "bundle_libevent")
    local skip_smoke_test = M.bool_option(options, "skip_smoke_test")

    if source then
        validate_path_syntax(source, "source")
    end
    for _, p in ipairs(patches) do
        validate_path_syntax(p, "patches")
    end
    if source and repo then
        error("options 'source' and 'repo' are mutually exclusive", 0)
    end

    local ver_ref_kind, ver_ref = M.parse_ref(version)
    if ref_opt then
        validate_ref(ref_opt)
    end
    if ver_ref and ref_opt then
        error("cannot combine version ref '" .. version .. "' with option 'git_ref'", 0)
    end

    local ref_val = ref_opt or ver_ref
    local ref_kind = ver_ref_kind or (ref_opt and "ref" or nil)

    if base and (source or repo or ref_val) then
        error("option 'base' cannot be combined with 'source', 'repo', or a git ref", 0)
    end

    local needs_source = compile
        or bundle_libevent
        or #patches > 0
        or #configure_args > 0
        or base ~= nil

    return {
        compile = compile,
        base = base,
        repo = repo,
        source = source,
        ref = ref_val,
        ref_kind = ref_kind,
        patches = patches,
        configure_args = configure_args,
        bundle_libevent = bundle_libevent,
        skip_smoke_test = skip_smoke_test,
        needs_source = needs_source,
    }
end

---@param mode "prebuilt"|"tarball"|"git"|"local"
---@param version string
---@param parsed ParsedOptions
---@param extra? table<string, any>
---@return InstallPlan
local function make_plan(mode, version, parsed, extra)
    ---@type InstallPlan
    local plan = {
        mode = mode,
        version = version,
        patches = parsed.patches,
        configure_args = parsed.configure_args,
        bundle_libevent = mode ~= "prebuilt" and parsed.bundle_libevent or false,
        skip_smoke_test = parsed.skip_smoke_test,
    }
    if extra then
        plan.release = extra.release
        plan.url = extra.url
        plan.sha256 = extra.sha256
        plan.repo = extra.repo
        plan.source = extra.source
        plan.ref = extra.ref
        plan.ref_kind = extra.ref_kind
    end
    return plan
end

---@param version string
---@param parsed ParsedOptions
---@return InstallPlan?
local function plan_non_release(version, parsed)
    if parsed.source then
        return make_plan("local", version, parsed, {
            source = parsed.source,
            ref = parsed.ref,
            ref_kind = parsed.ref_kind,
        })
    end
    if parsed.ref or parsed.repo then
        return make_plan("git", version, parsed, {
            repo = validate_repo(parsed.repo or M.TMUX_REPO),
            ref = parsed.ref or validate_ref(version),
            ref_kind = parsed.ref_kind or "ref",
        })
    end
    return nil
end

--- Pure install router shared by PreInstall and unit tests.
--- Never probes the host OS; relies solely on `runtime`, `version`, and `options`.
---@param version string
---@param options? table<string, any>
---@param runtime RuntimeInfo
---@param fetcher? fun(url: string, allow_missing?: boolean): any, any
---@return InstallPlan
function M.resolve_plan(version, options, runtime, fetcher)
    local target = M.platform_target(runtime)
    local fetch = fetcher or fetch_github_json
    local parsed = parse_options(version, options)

    local direct = plan_non_release(version, parsed)
    if direct then
        return direct
    end

    local release_ver = parsed.base or version

    if not parsed.needs_source then
        if release_ver == "preview" then
            local rel, null_s = fetch(TMUX_PREVIEW_API, false)
            local url, sha = find_prebuilt_asset(rel, target, null_s, nil)
            if not url then
                error(
                    "no tmux preview build found for platform '"
                        .. target
                        .. "' (use ref:master to build from git instead)",
                    0
                )
            end
            return make_plan("prebuilt", version, parsed, {
                url = url,
                sha256 = require_sha256(
                    sha,
                    "tmux preview (" .. target .. ")",
                    "use ref:master to build from git instead"
                ),
            })
        end

        local pinned = PINNED_BY_VERSION[release_ver]
        if pinned and pinned.prebuilt and pinned.prebuilt[target] then
            return make_plan("prebuilt", version, parsed, {
                release = release_ver,
                url = TMUX_BUILDS_BASE
                    .. "/v"
                    .. release_ver
                    .. "/tmux-"
                    .. release_ver
                    .. "-"
                    .. target
                    .. ".tar.gz",
                sha256 = pinned.prebuilt[target],
            })
        end

        if not pinned and is_release_version(release_ver) then
            local rel, null_s = fetch(
                "https://api.github.com/repos/tmux/tmux-builds/releases/tags/v" .. release_ver,
                true
            )
            local url, sha = find_prebuilt_asset(rel, target, null_s, release_ver)
            if url and sha then
                return make_plan("prebuilt", version, parsed, {
                    release = release_ver,
                    url = url,
                    sha256 = sha,
                })
            end
        end
    end

    if release_ver == "preview" then
        error(
            "cannot compile 'preview' from a release tarball: use ref:master or source instead",
            0
        )
    end

    local pinned = PINNED_BY_VERSION[release_ver]
    if pinned then
        return make_plan("tarball", version, parsed, {
            release = release_ver,
            url = TMUX_TARBALL_BASE .. "/" .. release_ver .. "/tmux-" .. release_ver .. ".tar.gz",
            sha256 = pinned.tarball_sha256,
        })
    end

    if is_release_version(release_ver) then
        local rel, null_s =
            fetch("https://api.github.com/repos/tmux/tmux/releases/tags/" .. release_ver, false)
        local url, sha = find_tarball_asset(rel, release_ver, null_s)
        if not url then
            error("release tarball tmux-" .. release_ver .. ".tar.gz not found on tmux/tmux", 0)
        end
        return make_plan("tarball", version, parsed, {
            release = release_ver,
            url = url,
            sha256 = require_sha256(
                sha,
                "tmux-" .. release_ver .. ".tar.gz",
                "use tag:" .. release_ver .. " to build from git instead"
            ),
        })
    end

    if parsed.base then
        error(
            "unknown base tmux version '" .. parsed.base .. "': use a tmux release such as 3.8",
            0
        )
    end
    error(
        "unknown tmux version '"
            .. tostring(version)
            .. "': use a tmux release (such as 3.8), preview, ref:<git-ref>, "
            .. "or set base, git_ref, or source for a custom version name",
        0
    )
end

--- Offline PostInstall plan builder: determines mode from options and extracted
--- root_path without repeating network requests made during PreInstall.
---@param version string
---@param options? table<string, any>
---@param root_path string
---@param file_mod? FileModule
---@return InstallPlan
function M.resolve_post_plan(version, options, root_path, file_mod)
    local file = file_mod or require("file")
    local parsed = parse_options(version, options)

    local direct = plan_non_release(version, parsed)
    if direct then
        return direct
    end

    local release_ver = parsed.base or version
    local has_configure = file.exists(file.join_path(root_path, "configure"))
    local mode = (not parsed.needs_source and (release_ver == "preview" or not has_configure))
            and "prebuilt"
        or "tarball"
    return make_plan(mode, version, parsed, {
        release = release_ver ~= "preview" and release_ver or nil,
    })
end

return M
