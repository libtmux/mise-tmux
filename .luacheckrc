std = "lua51"
max_line_length = 100
exclude_files = { "types/**" }

files["metadata.lua"] = { globals = { "PLUGIN" } }
files["hooks/"] = {
    globals = { "PLUGIN" },
    read_globals = { "RUNTIME" },
    self = false,
}
files["lib/build.lua"] = { read_globals = { "RUNTIME" } }
files["tests/unit_test.lua"] = { globals = { "PLUGIN", "RUNTIME" } }
