local Serialize = require("ghostlap.utils.serialize")
local M = {}


--- @class radar.LayoutSettings
--- @field enabled boolean whether the layout is enabled (and displayed in the menu{layout} view) (i'm still working on modal notations)
--- @field handler string namespace to the handler
--- @field pages string[] page names


--- @class radar.Config
--- @field enabled boolean
--- @field data_root? string data directory to use, default is `vim.fn.stdpath("data")`
--- @field remaps radar.Remap[] global remaps to apply for radar
--- @field layouts? table<string, radar.LayoutSettings> layout definitons, listing all layouts, their pages, and whether the are enabled


--- create required directories, loads config settings
function M.bootstrap(config)
    assert(config, "Config.bootstrap: config nil!")

    M.remaps = config.remaps or {}

    -- Single data root for all projects
    M.data_root = config.data_root or (vim.fn.stdpath("data") .. "/ghostlap.radar")
    M._init_directories()

    -- Load persisted config if it exists, otherwise use defaults
    --- @diagnostic disable-next-line: missing-fields (slight hack, but it's fine, completely localized here)
    local config_path = M.resolve_path({ config = M }, "data://config.lua")
    local persisted_config = M._load_persisted_config(config_path)
    local merged_config = M._merge_configs(config, persisted_config)
    M._save_config(merged_config, config_path)


    -- now we can make the layouts dirs (because what dirs are needed depends on what we have defined in the config)
    --- @diagnostic disable-next-line: missing-fields (slight hack, but it's fine, completely localized here)
    M._init_layout_state_dirs({ config = M }, merged_config.layouts)

    for k, v in pairs(merged_config) do
        M[k] = v
    end

    return M
end


-- Initialize required directory structure
function M._init_directories()
    vim.fn.mkdir(M.data_root, "p")
    -- No longer need layouts directory since we're loading them as modules
    vim.fn.mkdir(M.data_root .. "/files", "p")
    vim.fn.mkdir(M.data_root .. "/state", "p")
end


--- IMPORTANT: must call this after loading and merging the config so that we have all available layouts
--- @param state radar.State
--- @param layouts table<string, radar.LayoutSettings>
function M._init_layout_state_dirs(state, layouts)
    for layout_name, _ in pairs(layouts) do
        local layout_state_dir = M.resolve_path(state, "data://state/layouts/", layout_name)
        local pages_state_dir = layout_state_dir .. "/pages"
        vim.fn.mkdir(layout_state_dir, "p")
        vim.fn.mkdir(pages_state_dir, "p")
    end
end


-- Load persisted config or return default
function M._load_persisted_config(config_path)
    if vim.fn.filereadable(config_path) == 1 then
        local ok, config_data = pcall(dofile, config_path)
        if ok then
            return config_data
        else
            vim.notify(string.format("Error loading config: %s\nUsing defaults", config_data), vim.log.levels.WARN)
        end
    end

    -- Return default config if no persisted config exists
    return {
        layouts = require("ghostlap.radar.builtin.default_config").layouts
    }
end


-- Merge user_config -> persisted_config (user values override persisted)
function M._merge_configs(user_config, persisted_config)
    local final_config = vim.deepcopy(persisted_config or {})
    -- Ensure layouts exist
    final_config.layouts = final_config.layouts or {}
    return vim.tbl_deep_extend("force", final_config, user_config)
end


-- Save config to disk
function M._save_config(config, config_path)
    local file, file_err = io.open(config_path, "w")

    -- Create a copy without function values
    local serialize_config = vim.deepcopy(config)

    -- Remove remaps with function callbacks - these will be provided by user config
    if serialize_config.remaps then
        local filtered_remaps = {}
        for _, remap in ipairs(serialize_config.remaps) do
            if type(remap.rhs) ~= "function" then
                table.insert(filtered_remaps, remap)
            end
        end
        serialize_config.remaps = filtered_remaps
    end

    if file then
        local contents = "return " .. Serialize.serialize_lua(serialize_config)
        file:write(contents)
        file:close()
    else
        error(string.format("Error saving config to '%s': %s", config_path, file_err))
    end
end



--- Resolves file paths with special prefixes to actual system paths
--- @param state radar.State The state object containing config information
--- @param ... string Path segments to concatenate
--- @return string The resolved absolute path
function M.resolve_path(state, ...)
    local segments = {...}
    local path = table.concat(segments, "")
    local resolved_path = nil

    if path:match("^data://") then
        resolved_path = state.config.data_root .. path:gsub("^data://", "/")

    elseif path:match("^files://") then
        resolved_path = state.config.data_root .. "/files" .. path:gsub("^files://", "/")

    elseif path:match("^.+://") then
        error("this path seems wrong (if you have config:// then that shit is outdated): " .. path)

    else
        -- no special prefix, return the path unchanged
        resolved_path = path
    end

    return resolved_path
end


return M
