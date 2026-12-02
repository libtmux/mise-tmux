local file = require("file")

---@param path string
---@return boolean
local function is_non_dir_entry(path)
    if not file.exists(path) then
        return false
    end
    local st = file.stat(path)
    return not (st and st.is_dir)
end

---@param ctx EnvKeysCtx
---@return EnvKeyEntry[]
function PLUGIN:EnvKeys(ctx)
    local bin_dir = file.join_path(ctx.path, "bin")
    local bin_tmux = file.join_path(bin_dir, "tmux")
    local root_tmux = file.join_path(ctx.path, "tmux")

    local ok, cache = pcall(require, "mise.cache")
    if ok and cache and cache.watch_files then
        cache.watch_files({ bin_tmux, root_tmux })
    end

    -- Support `tmux = "path:/path/to/local-checkout"` where `./tmux` sits at the root.
    local path_dir = bin_dir
    if not is_non_dir_entry(bin_tmux) and is_non_dir_entry(root_tmux) then
        path_dir = ctx.path
    end
    return {
        { key = "PATH", value = path_dir },
    }
end
