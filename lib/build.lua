local M = {}

local LIBEVENT_VERSION = "2.1.12"
local LIBEVENT_URL = "https://github.com/libevent/libevent/releases/download/"
    .. "release-2.1.12-stable/libevent-2.1.12-stable.tar.gz"
local LIBEVENT_SHA256 = "92e6de1be9ec176428fd2367677e61ceffc2ee1cb119035037a27d346b0403bb"

local GIT_ENV_UNSET = "env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE"
    .. " -u GIT_COMMON_DIR -u GIT_OBJECT_DIRECTORY"
    .. " -u GIT_ALTERNATE_OBJECT_DIRECTORIES -u GIT_NAMESPACE"
    .. " GIT_TERMINAL_PROMPT=0"

---@param value string
---@return string
local function trim(value)
    return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

---@param value string
---@return string
function M.shell_quote(value)
    if type(value) ~= "string" then
        error("shell argument must be a string", 0)
    end
    if value:find("%z") then
        error("shell argument must not contain NUL bytes", 0)
    end
    return "'" .. value:gsub("'", "'\\''") .. "'"
end

--- Resolve user-supplied paths against HOME (`~/`), MISE_CONFIG_ROOT,
--- MISE_PROJECT_ROOT, or PWD because cmd.exec runs install hooks with cwd = $HOME.
---@param raw_path string
---@param option_name? string
---@param getenv? fun(name: string): string?
---@return string
function M.resolve_user_path(raw_path, option_name, getenv)
    local opt = option_name or "path"
    if type(raw_path) ~= "string" or raw_path == "" then
        error("option '" .. opt .. "' must be a non-empty string", 0)
    end
    if raw_path:find("[%z\r\n]") then
        error("option '" .. opt .. "' must not contain NUL or newline characters", 0)
    end
    if raw_path:sub(1, 1) == "/" then
        return raw_path
    end
    local get_env = getenv or os.getenv
    local file = require("file")
    if raw_path:sub(1, 2) == "~/" then
        local home = get_env("HOME")
        if not home or home == "" then
            error("option '" .. opt .. "' uses '~/' but HOME is not set", 0)
        end
        return file.join_path(home, raw_path:sub(3))
    end
    local base = nil
    for _, key in ipairs({ "MISE_CONFIG_ROOT", "MISE_PROJECT_ROOT", "PWD" }) do
        local candidate = get_env(key)
        if candidate and candidate ~= "" then
            base = candidate
            break
        end
    end
    if not base then
        error(
            "relative path '"
                .. raw_path
                .. "' in option '"
                .. opt
                .. "' cannot be resolved without MISE_CONFIG_ROOT, MISE_PROJECT_ROOT, or PWD; "
                .. "use '{{ config_root }}/"
                .. raw_path
                .. "' or an absolute path",
            0
        )
    end
    return file.join_path(base, raw_path)
end

--- Compute Darwin-specific ./configure flags for utf8proc and jemalloc.
--- On macOS, tmux >= 3.3 aborts ./configure unless utf8proc (and on >= 3.7c,
--- jemalloc) is explicitly enabled or disabled when headers are absent.
---@param configure_args string[]
---@param configure_text string
---@param has_utf8proc boolean
---@param has_jemalloc boolean
---@return string[]
function M.darwin_configure_flags(configure_args, configure_text, has_utf8proc, has_jemalloc)
    local has_utf8_arg = false
    local has_jem_arg = false
    local has_asan = false
    for _, arg in ipairs(configure_args or {}) do
        if arg:match("^%-%-?enable%-utf8proc") or arg:match("^%-%-?disable%-utf8proc") then
            has_utf8_arg = true
        elseif arg:match("^%-%-?enable%-jemalloc") or arg:match("^%-%-?disable%-jemalloc") then
            has_jem_arg = true
        elseif arg:match("^%-%-?enable%-asan$") or arg:match("^%-%-?enable%-asan=yes$") then
            has_asan = true
        end
    end

    local flags = {}
    local needs_utf8_choice = configure_text:find("LIBUTF8PROC", 1, true) ~= nil
        or configure_text:find("must give --enable-utf8proc", 1, true) ~= nil
    if
        not has_utf8_arg
        and needs_utf8_choice
        and configure_text:find("enable-utf8proc", 1, true)
    then
        table.insert(flags, has_utf8proc and "--enable-utf8proc" or "--disable-utf8proc")
    end
    if not has_jem_arg and configure_text:find("enable-jemalloc", 1, true) then
        local use_jemalloc = has_jemalloc and not has_asan
        table.insert(flags, use_jemalloc and "--enable-jemalloc" or "--disable-jemalloc")
    end
    return flags
end

---@param name string
---@return boolean
local function has_command(name)
    local cmd = require("cmd")
    local ok = pcall(cmd.exec, "command -v " .. M.shell_quote(name) .. " >/dev/null 2>&1")
    return ok
end

---@param specs { names: string[], label: string }[]
---@param reason string
local function require_commands(specs, reason)
    local missing = {}
    for _, spec in ipairs(specs) do
        local found = false
        for _, name in ipairs(spec.names) do
            if has_command(name) then
                found = true
                break
            end
        end
        if not found then
            table.insert(missing, spec.label)
        end
    end
    if #missing > 0 then
        error(
            "missing required build tool(s) for " .. reason .. ": " .. table.concat(missing, ", "),
            0
        )
    end
end

---@return integer
local function cpu_count()
    local cmd = require("cmd")
    local probe = RUNTIME.osType == "darwin" and "sysctl -n hw.ncpu" or "nproc"
    local ok, out = pcall(cmd.exec, probe)
    if ok and out then
        local n = tonumber(trim(out))
        if n and n >= 1 then
            return math.floor(n)
        end
    end
    return 2
end

---@param candidate? string
---@return string?
local function usable_tmp_root(candidate)
    if not candidate or candidate:sub(1, 1) ~= "/" or candidate:find("[%s:]") then
        return nil
    end
    local cleaned = candidate:gsub("/+$", "")
    if cleaned == "" then
        return nil
    end
    return cleaned
end

---@param prefix string
---@return string
local function make_temp_dir(prefix)
    local cmd = require("cmd")
    -- Autotools word-splits CPPFLAGS/LDFLAGS and PKG_CONFIG_PATH splits on ':'.
    local tmp_root = usable_tmp_root(os.getenv("TMPDIR")) or "/tmp"
    local template = tmp_root .. "/" .. prefix .. ".XXXXXX"
    return trim(cmd.exec("mktemp -d " .. M.shell_quote(template)))
end

--- Create a short temp directory so the tmux probe socket stays well below
--- macOS's 104-byte sun_path limit while respecting short sandbox TMPDIRs.
---@return string
local function make_short_socket_dir()
    local cmd = require("cmd")
    local tmp_root = usable_tmp_root(os.getenv("TMPDIR"))
    local base = (tmp_root and #tmp_root <= 60) and tmp_root or "/tmp"
    return trim(cmd.exec("mktemp -d " .. M.shell_quote(base .. "/mt.XXXXXX")))
end

---@param path string
---@param content string
local function write_text_file(path, content)
    local fh, err = io.open(path, "wb")
    if not fh then
        error("failed to write " .. path .. ": " .. tostring(err), 0)
    end
    local ok_w, write_err = fh:write(content)
    local ok_c, close_err = fh:close()
    if not ok_w then
        error("failed to write " .. path .. ": " .. tostring(write_err), 0)
    end
    if not ok_c then
        error("failed to close " .. path .. ": " .. tostring(close_err), 0)
    end
end

---@param src string
---@param dst string
local function copy_file(src, dst)
    local fin, err_in = io.open(src, "rb")
    if not fin then
        error("failed to read " .. src .. ": " .. tostring(err_in), 0)
    end
    local fout, err_out = io.open(dst, "wb")
    if not fout then
        fin:close()
        error("failed to write " .. dst .. ": " .. tostring(err_out), 0)
    end
    while true do
        local chunk = fin:read(65536)
        if not chunk then
            break
        end
        local ok, write_err = fout:write(chunk)
        if not ok then
            fin:close()
            fout:close()
            error("failed to copy " .. src .. " to " .. dst .. ": " .. tostring(write_err), 0)
        end
    end
    fin:close()
    local ok_c, close_err = fout:close()
    if not ok_c then
        error("failed to flush " .. dst .. ": " .. tostring(close_err), 0)
    end
end

---@param dir string
local function remove_dir_contents(dir)
    local file = require("file")
    for _, entry in ipairs(file.list(dir)) do
        file.remove(entry, { recursive = true })
    end
end

--- Two-step checked tar copy (avoids unchecked POSIX /bin/sh pipes).
---@param src string
---@param dst string
---@param tmp_tar string
---@param exclude_file? string
local function copy_tree_via_tar(src, dst, tmp_tar, exclude_file)
    local cmd = require("cmd")
    local file = require("file")
    file.mkdir(dst)
    local pack = "COPYFILE_DISABLE=1 tar "
    if exclude_file then
        pack = pack .. "-X " .. M.shell_quote(exclude_file) .. " "
    end
    pack = pack .. "-cf " .. M.shell_quote(tmp_tar) .. " -C " .. M.shell_quote(src) .. " ."
    cmd.exec(pack)
    local ok, err =
        pcall(cmd.exec, "tar -xf " .. M.shell_quote(tmp_tar) .. " -C " .. M.shell_quote(dst))
    pcall(file.remove, tmp_tar)
    if not ok then
        error("failed to extract staged tree into " .. dst .. ": " .. tostring(err), 0)
    end
end

---@param ref string
---@param ref_kind? "ref"|"branch"|"tag"|"rev"
---@return string[]
local function ref_candidates(ref, ref_kind)
    if ref_kind == "branch" then
        return { "refs/heads/" .. ref, ref }
    end
    if ref_kind == "tag" then
        return { "refs/tags/" .. ref, ref }
    end
    return { ref }
end

---@param root_path string
---@param src_dir string
---@param build_dir string
local function stage_tarball_source(root_path, src_dir, build_dir)
    local file = require("file")
    copy_tree_via_tar(root_path, src_dir, file.join_path(build_dir, "stage-src.tar"), nil)
    remove_dir_contents(root_path)
end

---@param plan InstallPlan
---@param src_dir string
local function stage_git_source(plan, src_dir)
    local cmd = require("cmd")
    local file = require("file")
    require_commands({ { names = { "git" }, label = "git" } }, "git builds")
    file.mkdir(src_dir)

    local repo_url = assert(plan.repo, "git build requires repo")
    local ref = assert(plan.ref, "git build requires ref")
    local repo = M.shell_quote(repo_url)
    local ref_kind = plan.ref_kind
    local git_safe = GIT_ENV_UNSET .. " git -c protocol.ext.allow=never -c core.autocrlf=false"

    cmd.exec(GIT_ENV_UNSET .. " git init -q", { cwd = src_dir })
    cmd.exec(git_safe .. " remote add origin -- " .. repo, { cwd = src_dir })

    local candidates = ref_candidates(ref, ref_kind)
    local is_named_ref = ref_kind == "branch" or ref_kind == "tag" or ref:sub(1, 5) == "refs/"

    local fetched_head = false
    for _, spec in ipairs(candidates) do
        local qspec = M.shell_quote(spec)
        local ok = pcall(cmd.exec, git_safe .. " fetch -q --depth 1 origin -- " .. qspec, {
            cwd = src_dir,
        })
        if not ok and is_named_ref then
            -- Retry single-ref unshallow fetch for remotes that disallow --depth.
            ok = pcall(cmd.exec, git_safe .. " fetch -q origin -- " .. qspec, { cwd = src_dir })
        end
        if ok then
            fetched_head = true
            break
        end
    end

    if fetched_head then
        cmd.exec(git_safe .. " checkout -q --detach FETCH_HEAD --", { cwd = src_dir })
        return
    end

    if is_named_ref then
        error("failed to fetch git ref '" .. ref .. "' from " .. repo_url, 0)
    end

    -- Fallback for commit SHAs on remotes/local repos that disallow unadvertised SHA fetch.
    cmd.exec(git_safe .. " fetch -q --tags origin", { cwd = src_dir })
    local ok_co, err_co = pcall(
        cmd.exec,
        git_safe .. " checkout -q --detach " .. M.shell_quote(ref) .. " --",
        { cwd = src_dir }
    )
    if not ok_co then
        ok_co, err_co = pcall(
            cmd.exec,
            git_safe .. " checkout -q --detach " .. M.shell_quote("origin/" .. ref) .. " --",
            { cwd = src_dir }
        )
    end
    if not ok_co then
        error(
            "failed to checkout git ref '"
                .. ref
                .. "' from "
                .. repo_url
                .. ": "
                .. tostring(err_co),
            0
        )
    end
end

---@param src_dir string
local function clean_staged_local_tree(src_dir)
    local cmd = require("cmd")
    local file = require("file")
    for _, rel in ipairs({
        "Makefile",
        "config.status",
        "config.cache",
        "config.log",
        "cmd-parse.c",
        "tmux",
        ".deps",
        "compat/.deps",
    }) do
        local p = file.join_path(src_dir, rel)
        if file.stat(p) then
            pcall(file.remove, p, { recursive = true })
        end
    end
    pcall(cmd.exec, "rm -f ./*.o ./compat/*.o", { cwd = src_dir })
end

---@param plan InstallPlan
---@param src_dir string
---@param build_dir string
---@return boolean force_autogen
local function stage_local_source(plan, src_dir, build_dir)
    local cmd = require("cmd")
    local file = require("file")
    local source_opt = assert(plan.source, "local build requires source")
    local source_dir = M.resolve_user_path(source_opt, "source")
    local is_dir = pcall(cmd.exec, "test -d " .. M.shell_quote(source_dir))
    if not is_dir then
        error("local source directory does not exist: " .. source_dir, 0)
    end
    file.mkdir(src_dir)

    if plan.ref then
        require_commands({ { names = { "git" }, label = "git" } }, "local source with ref")
        local tmp_tar = file.join_path(build_dir, "local-ref.tar")
        local exported = false
        local last_err = nil
        for _, spec in ipairs(ref_candidates(plan.ref, plan.ref_kind)) do
            local ok, err = pcall(
                cmd.exec,
                GIT_ENV_UNSET
                    .. " git -C "
                    .. M.shell_quote(source_dir)
                    .. " archive --format=tar -o "
                    .. M.shell_quote(tmp_tar)
                    .. " "
                    .. M.shell_quote(spec)
            )
            if ok then
                exported = true
                break
            end
            last_err = err
            pcall(file.remove, tmp_tar)
        end
        if not exported then
            error(
                "failed to export ref '"
                    .. plan.ref
                    .. "' from local source "
                    .. source_dir
                    .. ": "
                    .. tostring(last_err),
                0
            )
        end
        local ok_x, err_x = pcall(
            cmd.exec,
            "tar -xf " .. M.shell_quote(tmp_tar) .. " -C " .. M.shell_quote(src_dir)
        )
        pcall(file.remove, tmp_tar)
        if not ok_x then
            error(
                "failed to extract ref '"
                    .. plan.ref
                    .. "' from local source "
                    .. source_dir
                    .. ": "
                    .. tostring(err_x),
                0
            )
        end
        return false
    end

    -- Exclude .git so large object stores stay untouched and patch application sees a plain tree.
    local exclude_file = file.join_path(build_dir, "tar-exclude")
    write_text_file(exclude_file, ".git\n./.git\n")
    copy_tree_via_tar(
        source_dir,
        src_dir,
        file.join_path(build_dir, "local-tree.tar"),
        exclude_file
    )
    pcall(file.remove, exclude_file)
    clean_staged_local_tree(src_dir)
    return file.exists(file.join_path(src_dir, "autogen.sh"))
end

---@param patch_text string
---@return boolean
local function patch_touches_autotools(patch_text)
    for line in (patch_text .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        if
            (line:sub(1, 4) == "--- " or line:sub(1, 4) == "+++ " or line:sub(1, 5) == "diff ")
            and (line:find("configure%.ac") or line:find("Makefile%.am"))
        then
            return true
        end
    end
    return false
end

---@param src_dir string
---@param build_dir string
---@param patch_paths string[]
---@return boolean touched_autotools
local function apply_patches(src_dir, build_dir, patch_paths)
    if #patch_paths == 0 then
        return false
    end
    local cmd = require("cmd")
    local file = require("file")
    local resolved = {}
    local touched_autotools = false
    for _, raw in ipairs(patch_paths) do
        local p = M.resolve_user_path(raw, "patches")
        local qp = M.shell_quote(p)
        if not pcall(cmd.exec, "test -f " .. qp) then
            error("patch file not found: " .. p, 0)
        end
        if not pcall(cmd.exec, "test -s " .. qp) then
            error("patch file is empty: " .. p, 0)
        end
        local ok_read, text = pcall(file.read, p)
        if ok_read and type(text) == "string" and patch_touches_autotools(text) then
            touched_autotools = true
        end
        table.insert(resolved, p)
    end

    local use_git = has_command("git")
    if not use_git then
        require_commands({ { names = { "patch" }, label = "git or patch" } }, "applying patches")
    end

    local git_apply_env = GIT_ENV_UNSET .. " GIT_CEILING_DIRECTORIES=" .. M.shell_quote(build_dir)

    for _, p in ipairs(resolved) do
        local qp = M.shell_quote(p)
        if use_git then
            local ok_check, err_check =
                pcall(cmd.exec, git_apply_env .. " git apply --check -- " .. qp, { cwd = src_dir })
            if not ok_check then
                error("patch failed check (" .. p .. "): " .. tostring(err_check), 0)
            end
            cmd.exec(git_apply_env .. " git apply -- " .. qp, { cwd = src_dir })
        else
            local ok_patch, err_patch =
                pcall(cmd.exec, "patch -p1 -N -i " .. qp .. " </dev/null", { cwd = src_dir })
            if not ok_patch then
                error("patch failed (" .. p .. "): " .. tostring(err_patch), 0)
            end
        end
    end
    return touched_autotools
end

---@param existing? string
---@param prefix string
---@param sep string
---@return string
local function prepend_env(existing, prefix, sep)
    if existing and existing ~= "" then
        return prefix .. sep .. existing
    end
    return prefix
end

---@param existing? string
---@param suffix string
---@param sep string
---@return string
local function append_env(existing, suffix, sep)
    if existing and existing ~= "" then
        return existing .. sep .. suffix
    end
    return suffix
end

---@return string
local function darwin_brew_prefix()
    return RUNTIME.archType == "arm64" and "/opt/homebrew" or "/usr/local"
end

---@param build_env table<string, string>
---@param pkg_name string
---@param brew_pkg string
---@return boolean
local function darwin_probe_pkg(build_env, pkg_name, brew_pkg)
    local cmd = require("cmd")
    local file = require("file")
    if pcall(cmd.exec, "pkg-config --exists " .. M.shell_quote(pkg_name), { env = build_env }) then
        return true
    end
    local pc_dir = darwin_brew_prefix() .. "/opt/" .. brew_pkg .. "/lib/pkgconfig"
    if file.exists(file.join_path(pc_dir, pkg_name .. ".pc")) then
        local next_path =
            append_env(build_env.PKG_CONFIG_PATH or os.getenv("PKG_CONFIG_PATH"), pc_dir, ":")
        if
            pcall(
                cmd.exec,
                "pkg-config --exists " .. M.shell_quote(pkg_name),
                { env = { PKG_CONFIG_PATH = next_path } }
            )
        then
            build_env.PKG_CONFIG_PATH = next_path
            return true
        end
    end
    return false
end

---@param build_dir string
---@param jobs integer
---@param force_bundle boolean
---@return table<string, string>
local function ensure_libevent(build_dir, jobs, force_bundle)
    local cmd = require("cmd")
    local file = require("file")
    local build_env = {}

    if not force_bundle then
        local probe = "pkg-config --exists 'libevent_core >= 2'"
            .. " || pkg-config --exists 'libevent >= 2'"
        if pcall(cmd.exec, probe) then
            return build_env
        end
        if RUNTIME.osType == "darwin" then
            local pc = darwin_brew_prefix() .. "/opt/libevent/lib/pkgconfig"
            if
                file.exists(file.join_path(pc, "libevent_core.pc"))
                or file.exists(file.join_path(pc, "libevent.pc"))
            then
                local pc_path = prepend_env(os.getenv("PKG_CONFIG_PATH"), pc, ":")
                if pcall(cmd.exec, probe, { env = { PKG_CONFIG_PATH = pc_path } }) then
                    build_env.PKG_CONFIG_PATH = pc_path
                    return build_env
                end
            end
        end
    end

    local http = require("http")
    local checksum = require("checksum")
    local archiver = require("archiver")
    local log = require("log")

    log.info("Building bundled static libevent " .. LIBEVENT_VERSION)

    local archive_name = "libevent-" .. LIBEVENT_VERSION .. "-stable.tar.gz"
    local work_archive = file.join_path(build_dir, archive_name)
    local cache_dir = RUNTIME.cacheDirPath
    local cache_archive = cache_dir and file.join_path(cache_dir, archive_name) or nil
    local expected = "sha256:" .. LIBEVENT_SHA256

    -- Stage and verify inside private build_dir to prevent TOCTOU races across parallel installs.
    local verified = false
    if cache_archive and file.exists(cache_archive) then
        if pcall(copy_file, cache_archive, work_archive) then
            verified = pcall(checksum.verify, work_archive, expected)
            if not verified then
                pcall(file.remove, work_archive)
            end
        end
    end
    if not verified then
        http.download_file({ url = LIBEVENT_URL }, work_archive)
        checksum.verify(work_archive, expected)
        if cache_dir and cache_archive then
            pcall(file.mkdir, cache_dir)
            local tag = build_dir:match("([^/]+)$") or "tmp"
            local cache_tmp = file.join_path(cache_dir, "." .. archive_name .. "." .. tag)
            if pcall(copy_file, work_archive, cache_tmp) then
                if not pcall(file.move, cache_tmp, cache_archive) then
                    pcall(file.remove, cache_tmp)
                end
            else
                pcall(file.remove, cache_tmp)
            end
        end
    end

    local le_src = file.join_path(build_dir, "libevent-src")
    local le_prefix = file.join_path(build_dir, "libevent-static")
    local le_lib = file.join_path(le_prefix, "lib")
    local le_inc = file.join_path(le_prefix, "include")
    file.mkdir(le_src)
    archiver.decompress(work_archive, le_src, { strip_components = 1 })

    cmd.exec(
        "./configure --prefix="
            .. M.shell_quote(le_prefix)
            .. " --libdir="
            .. M.shell_quote(le_lib)
            .. " --disable-shared --enable-static --disable-openssl"
            .. " --disable-thread-support --disable-samples --disable-libevent-regress",
        { cwd = le_src }
    )
    cmd.exec("make -j" .. tostring(jobs), { cwd = le_src })
    cmd.exec("make install", { cwd = le_src })

    local lib_core_a = file.join_path(le_lib, "libevent_core.a")
    local lib_a = file.join_path(le_lib, "libevent.a")
    if not file.exists(lib_core_a) or not file.exists(lib_a) then
        error("bundled static libevent build did not produce " .. lib_core_a .. " and " .. lib_a, 0)
    end

    local pc_dir = file.join_path(le_lib, "pkgconfig")
    build_env.PKG_CONFIG_PATH = prepend_env(os.getenv("PKG_CONFIG_PATH"), pc_dir, ":")
    build_env.CPPFLAGS = prepend_env(os.getenv("CPPFLAGS"), "-I" .. le_inc, " ")
    build_env.LDFLAGS = prepend_env(os.getenv("LDFLAGS"), "-L" .. le_lib, " ")
    build_env.LIBEVENT_CORE_CFLAGS = "-I" .. le_inc
    build_env.LIBEVENT_CORE_LIBS = lib_core_a
    build_env.LIBEVENT_CFLAGS = "-I" .. le_inc
    build_env.LIBEVENT_LIBS = lib_a
    return build_env
end

--- Normalize a tmux-builds prebuilt extraction (root ./tmux) into bin/tmux.
---@param root_path string
function M.normalize_prebuilt(root_path)
    local cmd = require("cmd")
    local file = require("file")

    local bin_dir = file.join_path(root_path, "bin")
    local bin_tmux = file.join_path(bin_dir, "tmux")
    local root_tmux = file.join_path(root_path, "tmux")

    local bin_dir_st = file.stat(bin_dir)
    if bin_dir_st and (bin_dir_st.is_symlink or not bin_dir_st.is_dir) then
        error("expected regular directory 'bin' in prebuilt archive under " .. root_path, 0)
    end

    local bin_st = file.stat(bin_tmux)
    if bin_st then
        if not bin_st.is_file or bin_st.is_symlink then
            error("expected regular file 'bin/tmux' in prebuilt archive under " .. root_path, 0)
        end
    else
        local st = file.stat(root_tmux)
        if not st or not st.is_file or st.is_symlink then
            error("expected regular file 'tmux' in prebuilt archive under " .. root_path, 0)
        end
        file.mkdir(bin_dir)
        file.move(root_tmux, bin_tmux)
    end
    cmd.exec("chmod 0755 " .. M.shell_quote(bin_tmux))
end

---@param plan InstallPlan
---@param root_path string
function M.install_from_source(plan, root_path)
    local cmd = require("cmd")
    local file = require("file")

    require_commands({
        { names = { "cc", "gcc", "clang" }, label = "a C compiler (cc, gcc, or clang)" },
        { names = { "make" }, label = "make" },
        { names = { "pkg-config" }, label = "pkg-config" },
        { names = { "bison", "yacc", "byacc" }, label = "bison or byacc" },
    }, "compiling tmux")

    local build_dir = make_temp_dir("mise-tmux-build")
    local ok, err = pcall(function()
        local src_dir = file.join_path(build_dir, "src")
        local force_autogen = false
        if plan.mode == "tarball" then
            stage_tarball_source(root_path, src_dir, build_dir)
        elseif plan.mode == "git" then
            stage_git_source(plan, src_dir)
        elseif plan.mode == "local" then
            force_autogen = stage_local_source(plan, src_dir, build_dir)
        else
            error("unexpected source build mode: " .. tostring(plan.mode), 0)
        end

        local touched_autotools = apply_patches(src_dir, build_dir, plan.patches)
        local configure_path = file.join_path(src_dir, "configure")
        local has_autogen = file.exists(file.join_path(src_dir, "autogen.sh"))
        if
            not file.exists(configure_path)
            or (force_autogen and has_autogen)
            or touched_autotools
        then
            require_commands({
                { names = { "autoconf" }, label = "autoconf" },
                { names = { "automake" }, label = "automake" },
            }, "generating configure from source")
            if has_autogen then
                cmd.exec("sh autogen.sh", { cwd = src_dir })
            else
                cmd.exec("autoreconf -fi", { cwd = src_dir })
            end
        end

        local jobs = cpu_count()
        local build_env = ensure_libevent(build_dir, jobs, plan.bundle_libevent)

        -- Stage make install into a space-free temp prefix: tmux's Makefile
        -- leaves $(DESTDIR)$(mandir) unquoted in install-exec-hook.
        local stage_prefix = file.join_path(build_dir, "install")
        file.mkdir(stage_prefix)

        local cfg_parts = {
            "./configure",
            "--prefix=" .. M.shell_quote(stage_prefix),
        }
        if RUNTIME.osType == "darwin" then
            local ok_cfg_read, cfg_text = pcall(file.read, configure_path)
            if ok_cfg_read and type(cfg_text) == "string" then
                local has_utf8 = darwin_probe_pkg(build_env, "libutf8proc", "utf8proc")
                local has_jem = darwin_probe_pkg(build_env, "jemalloc", "jemalloc")
                local user_disabled_utf8 = false
                for _, arg in ipairs(plan.configure_args) do
                    if arg:match("^%-%-?disable%-utf8proc") then
                        user_disabled_utf8 = true
                        break
                    end
                end
                -- tmux < 3.4 checks utf8proc via AC_CHECK_HEADER/AC_SEARCH_LIBS
                -- without pkg-config, so append Homebrew flags for Apple Silicon.
                if
                    has_utf8
                    and not user_disabled_utf8
                    and not cfg_text:find("LIBUTF8PROC", 1, true)
                then
                    local ok_c, cflags =
                        pcall(cmd.exec, "pkg-config --cflags libutf8proc", { env = build_env })
                    local ok_l, ldflags =
                        pcall(cmd.exec, "pkg-config --libs-only-L libutf8proc", { env = build_env })
                    if ok_c and ok_l then
                        cflags = trim(cflags or "")
                        ldflags = trim(ldflags or "")
                        if cflags ~= "" then
                            build_env.CPPFLAGS =
                                append_env(build_env.CPPFLAGS or os.getenv("CPPFLAGS"), cflags, " ")
                        end
                        if ldflags ~= "" then
                            build_env.LDFLAGS =
                                append_env(build_env.LDFLAGS or os.getenv("LDFLAGS"), ldflags, " ")
                        end
                    else
                        has_utf8 = false
                    end
                end
                for _, flag in
                    ipairs(
                        M.darwin_configure_flags(plan.configure_args, cfg_text, has_utf8, has_jem)
                    )
                do
                    table.insert(cfg_parts, M.shell_quote(flag))
                end
            end
        end
        for _, arg in ipairs(plan.configure_args) do
            table.insert(cfg_parts, M.shell_quote(arg))
        end

        local cfg_ok, cfg_err =
            pcall(cmd.exec, table.concat(cfg_parts, " "), { cwd = src_dir, env = build_env })
        if not cfg_ok then
            local msg = tostring(cfg_err)
            local low = msg:lower()
            local hint = nil
            if low:find("curses") then
                hint = "install ncurses development headers"
            elseif low:find("utf8proc") then
                hint = "install utf8proc or pass --disable-utf8proc"
            elseif low:find("jemalloc") then
                hint = "install jemalloc or pass --disable-jemalloc"
            end
            if hint then
                error("tmux ./configure failed (" .. hint .. "): " .. msg, 0)
            end
            error("tmux ./configure failed: " .. msg, 0)
        end

        cmd.exec("make -j" .. tostring(jobs), { cwd = src_dir, env = build_env })
        cmd.exec("make install", { cwd = src_dir, env = build_env })
        file.mkdir(root_path)
        remove_dir_contents(root_path)
        copy_tree_via_tar(stage_prefix, root_path, file.join_path(build_dir, "stage-out.tar"), nil)
    end)

    pcall(file.remove, build_dir, { recursive = true })
    if not ok then
        error(err, 0)
    end
end

---@param root_path string
---@param plan InstallPlan
function M.verify_install(root_path, plan)
    local cmd = require("cmd")
    local file = require("file")

    local bin_tmux = file.join_path(root_path, "bin", "tmux")
    local st = file.stat(bin_tmux)
    if not st or not st.is_file or st.is_symlink then
        error("installed tmux binary is missing or is a symlink: " .. bin_tmux, 0)
    end

    local version_out = trim(cmd.exec(M.shell_quote(bin_tmux) .. " -V", { timeout = 5 }))
    if version_out:sub(1, 5) ~= "tmux " then
        error("unexpected output from 'tmux -V': " .. version_out, 0)
    end

    local expect_exact = (
        plan.mode == "prebuilt" or (plan.mode == "tarball" and #plan.patches == 0)
    )
        and plan.release ~= nil
        and plan.version == plan.release
    if expect_exact and version_out ~= ("tmux " .. plan.release) then
        error(
            "installed tmux reported '"
                .. version_out
                .. "', expected 'tmux "
                .. plan.release
                .. "'",
            0
        )
    end

    if plan.skip_smoke_test then
        return
    end

    local probe_dir = make_short_socket_dir()
    local sock = file.join_path(probe_dir, "s")
    local qbin = M.shell_quote(bin_tmux)
    local qsock = M.shell_quote(sock)
    local probe_env = "env -u TMUX -u TMUX_PANE SHELL=/bin/sh "
    -- Pass two argv tokens (`sleep 10`) so tmux execvp's directly without $SHELL.
    local probe_cmd = probe_env
        .. qbin
        .. " -f /dev/null -S "
        .. qsock
        .. " new-session -d -s probe sleep 10"
        .. " && "
        .. probe_env
        .. qbin
        .. " -f /dev/null -S "
        .. qsock
        .. " display-message -p '#{version}'"

    local ok, out = pcall(cmd.exec, probe_cmd, { timeout = 10 })
    pcall(
        cmd.exec,
        probe_env .. qbin .. " -f /dev/null -S " .. qsock .. " kill-server",
        { timeout = 5 }
    )
    pcall(file.remove, probe_dir, { recursive = true })

    if not ok then
        error(
            "tmux daemon smoke test failed (set skip_smoke_test = true in restricted sandboxes): "
                .. tostring(out),
            0
        )
    end
    if trim(out) == "" then
        error("tmux daemon smoke test returned an empty version", 0)
    end
end

return M
