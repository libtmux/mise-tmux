local file = require("file")

---@param content string
---@return string?
local function parse_version_text(content)
    content = content:gsub("^\239\187\191", "")
    for line in (content .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        local stripped = line:gsub("#.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if stripped ~= "" then
            return stripped
        end
    end
    return nil
end

---@param ctx ParseLegacyFileCtx
---@return ParseLegacyFileResult
function PLUGIN:ParseLegacyFile(ctx)
    local content = file.read(ctx.filepath)
    return { version = parse_version_text(content) }
end
