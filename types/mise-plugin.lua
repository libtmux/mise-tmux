---@meta

---@class RuntimeInfo
---@field osType "linux"|"darwin"|"windows"|string
---@field archType "amd64"|"arm64"|string
---@field version string
---@field pluginDirPath string
---@field cacheDirPath? string

---@type RuntimeInfo
RUNTIME = {
    osType = "linux",
    archType = "amd64",
    version = "0.6.0",
    pluginDirPath = "",
}

---@class PluginMetadata
---@field name string
---@field version string
---@field description? string
---@field homepage? string
---@field license? string
---@field legacyFilenames? string[]
---@field Available? fun(self: PluginMetadata, ctx: AvailableCtx): AvailableVersion[]
---@field PreInstall? fun(self: PluginMetadata, ctx: PreInstallCtx): PreInstallResult
---@field PostInstall? fun(self: PluginMetadata, ctx: PostInstallCtx)
---@field EnvKeys? fun(self: PluginMetadata, ctx: EnvKeysCtx): EnvKeyEntry[]
---@field ParseLegacyFile? fun(self: PluginMetadata, ctx: ParseLegacyFileCtx): ParseLegacyFileResult

---@type PluginMetadata
PLUGIN = {
    name = "",
    version = "",
}

---@class AvailableCtx
---@field args string[]

---@class AvailableVersion
---@field version string
---@field rolling? boolean
---@field checksum? string
---@field created_at? string

---@class PreInstallCtx
---@field version string
---@field options? table<string, any>

---@class PreInstallResult
---@field version string
---@field url? string
---@field sha256? string

---@class SdkInfo
---@field name string
---@field version string
---@field path string

---@class PostInstallCtx
---@field rootPath string
---@field runtimeVersion? string
---@field sdkInfo? table<string, SdkInfo>
---@field options? table<string, any>

---@class EnvKeysCtx
---@field path string
---@field version string
---@field main SdkInfo
---@field sdkInfo table<string, SdkInfo>
---@field options? table<string, any>

---@class EnvKeyEntry
---@field key string
---@field value string

---@class ParseLegacyFileCtx
---@field filename string
---@field filepath string
---@field getInstalledVersions fun(self: ParseLegacyFileCtx): string[]

---@class ParseLegacyFileResult
---@field version? string

---@class FileStat
---@field size integer
---@field is_file boolean
---@field is_dir boolean
---@field is_symlink boolean

---@class FileModule
---@field join_path fun(...: string): string
---@field exists fun(path: string): boolean
---@field stat? fun(path: string): FileStat?
---@field read? fun(path: string): string
---@field list? fun(dir: string): string[]
---@field move? fun(from: string, to: string)
---@field mkdir? fun(path: string)
---@field remove? fun(path: string, opts?: { recursive?: boolean })
