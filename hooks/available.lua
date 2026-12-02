local releases = require("releases")

---@param _ctx AvailableCtx
---@return AvailableVersion[]
function PLUGIN:Available(_ctx)
    return releases.list_available(RUNTIME)
end
