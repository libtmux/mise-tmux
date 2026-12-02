local releases = require("releases")

---@param ctx PreInstallCtx
---@return PreInstallResult
function PLUGIN:PreInstall(ctx)
    local plan = releases.resolve_plan(ctx.version, ctx.options, RUNTIME)
    if plan.url then
        return {
            version = plan.version,
            url = plan.url,
            sha256 = plan.sha256,
        }
    end
    return { version = plan.version }
end
