local build = require("build")
local releases = require("releases")

---@param ctx PostInstallCtx
function PLUGIN:PostInstall(ctx)
    local sdk = ctx.sdkInfo and ctx.sdkInfo[PLUGIN.name]
    local version = ctx.runtimeVersion or (sdk and sdk.version) or ""
    local plan = releases.resolve_post_plan(version, ctx.options, ctx.rootPath)

    if plan.mode == "prebuilt" then
        build.normalize_prebuilt(ctx.rootPath)
    else
        build.install_from_source(plan, ctx.rootPath)
    end

    build.verify_install(ctx.rootPath, plan)
end
