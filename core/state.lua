local Config = require("ghostlap.radar.config")
local Layout = require("ghostlap.radar.layout")
local Serialize = require("ghostlap.utils.serialize")


-- surely i can find a cleaner way to do this typing some day
--- @alias radar.LayoutName "reckon"|"signal"|"fiefdom"|"menu"|"test_runner"|"radar"
--- @alias radar.TypedLayout radar.ReckonLayout|radar.SignalLayout|radar.MenuLayout|radar.TestRunnerLayout|radar.RadarLayout

--- @class radar.Layouts
--- @field reckon radar.ReckonLayout
--- @field signal radar.SignalLayout
--- @field menu radar.MenuLayout
--- @field test_runner radar.TestRunnerLayout
--- @field recap radar.RecapLayout
--- @field radar radar.RadarLayout


--- @class radar.State
--- @field config radar.Config
--- @field active_layout? string
--- @field previous_layout? string
--- @field layouts radar.Layouts
local M = {}


--- @param config radar.Config
--- @return radar.State
function M.new(config)
    local self = {
        config = config,
        layouts = {},
        active_layout = nil,
        previous_layout = nil,
    }

    local mt = setmetatable(self, { __index = M })

    mt:load_layouts()
    return mt
end


--- @param self radar.State
--- @return radar.State
function M:load_layouts()
    local layouts = {}

    for layout_name, settings in pairs(self.config.layouts) do
        if settings.enabled then
            -- Load layout config as a module
            local layout_module_path = "ghostlap.radar.layouts." .. layout_name .. ".config"
            ---@type boolean, radar.LayoutConfig
            local ok, layout_config = pcall(require, layout_module_path)

            if not ok then
                vim.notify("Failed to load layout config: " .. layout_name .. " from " .. layout_module_path, vim.log.levels.ERROR)
                goto continue
            end

            layouts[layout_name] = Layout.new(self, layout_config)
        end
        ::continue::
    end

    self.layouts = layouts

    return self
end


--- @return radar.Layout?
function M:get_active_layout()
    return self.active_layout and self.layouts[self.active_layout]
end


--- Get a page by name from any open layout
--- @param layout_name_or_layout string|radar.Layout the name of the layout the page belongs to
--- @param page_name string the name of the page to find
--- @return radar.Page?
function M:get_page(layout_name_or_layout, page_name)
    local layout_name
    if type(layout_name_or_layout) == "table" then
        layout_name = layout_name_or_layout.config.name --[[@as radar.LayoutName]]
    else
        layout_name = layout_name_or_layout
    end

    -- Direct access to typed layouts
    local layout = self.layouts[layout_name] --[[@as radar.TypedLayout]]
    if not layout then
        error("no layout for " .. vim.inspect(layout_name_or_layout))
        return
    end

    return layout.pages[page_name]
end


--- Get a page from the active layout by winnr
--- @param winnr number
--- @return radar.Page?
function M:get_page_by_winnr(winnr)
    local active_layout = self:get_active_layout()
    assert(active_layout, "get_page_by_winnr no active layout!")
    for _, page in ipairs(active_layout:get_pages()) do
        if page.winnr == winnr then
            return page
        end
    end
end


--- open a layout
--- @param layout_name string
function M:open_layout(layout_name)
    local layout = self.layouts[layout_name] --[[@as radar.Layout]]

    if not layout then
        vim.notify(string.format("layout not found: %s", layout_name), vim.log.levels.ERROR)
        return
    end

    -- figure out where to put this
    if self.active_layout then
        self.previous_layout = self.active_layout
    end
    self.active_layout = layout_name

    layout:open(self)
end


--- close a layout
--- @param layout_name? string layout name to close, uses state.active_layout if nil
function M:close_layout(layout_name)
    layout_name = layout_name or self.active_layout
    if not layout_name then
        vim.notify("state.close_layout: no active layout", vim.log.levels.WARN)
        return
    end

    local layout = self.layouts[layout_name]

    if not layout then
        vim.notify(string.format("state.close_layout: layout not found: %s", layout_name), vim.log.levels.WARN)
        return
    end

    local previous_layout = self.previous_layout

    -- [2025-06-20 Fri 22:44:55] i'm doing this so that you can close signal but still maintain the active layout
    -- there's probably some more robust logic here where you check like "is overlay layout" type or smth,
    -- but i'll do the "are pages still open" check
    -- actually, sorry you can kill this whole block when you come back later to clean up lol
    -- i'm going to do the overlay check
    if layout.config.layout_type == "overlay" then
        self.active_layout = previous_layout
        -- Don't update previous_layout for overlays - they should restore to what was underneath
    else
        self.previous_layout = self.active_layout
        self.active_layout = nil
    end
    layout:close(self)
end


--- Saves a page's state to disk
--- @param page radar.Page
--- @return boolean success Whether the save was successful
function M:save_page_state(page)
    if not page.state then
        vim.notify("No state to save for page: " .. page.config.name, vim.log.levels.WARN)
        return false
    end

    local state_path = Config.resolve_path(self, "data://state/layouts/", page.layout.name, "/pages/", page.config.name, ".lua")
    local serialized = "return " .. Serialize.serialize_lua(page.state)

    local success, err = pcall(function()
        local file = io.open(state_path, "w")
        if file then
            file:write(serialized)
            file:close()
            return true
        else
            error("Could not open file for writing: " .. state_path)
        end
    end)

    if success then
        return true
    else
        vim.notify("Failed to save state for page: " .. page.config.name .. " - " .. tostring(err), vim.log.levels.ERROR)
        return false
    end
end


--- @param state_path string the file_path to the state file
--- @return table?
local function _load_state(state_path)
    if vim.fn.filereadable(state_path) == 0 then
        return nil
    end

    local ok, loaded_state = pcall(dofile, state_path)

    if ok and type(loaded_state) == "table" then
        return loaded_state
    else
        vim.notify("Failed to load state for: " .. state_path, vim.log.levels.ERROR)
        return nil
    end
end


--- Loads a page's state from disk
--- @param layout_name string
--- @param page_name string
--- @return table? state The loaded state, or nil if loading failed
function M:load_page_state(layout_name, page_name)
    local state_path = Config.resolve_path(self, "data://state/layouts/", layout_name, "/pages/", page_name, ".lua")
    local loaded_state = _load_state(state_path)
    return loaded_state
    -- if vim.fn.filereadable(state_path) == 0 then
    --     return vim.deepcopy(page.config.default_state or {})
    -- end
    --
    -- local ok, loaded_state = pcall(dofile, state_path)
    --
    -- if ok and type(loaded_state) == "table" then
    --     return loaded_state
    -- else
    --     vim.notify("Failed to load state for page: " .. page.config.name, vim.log.levels.ERROR)
    --     return vim.deepcopy(page.config.default_state or {})
    -- end
end


--- Saves a layout's state to disk
--- @param layout radar.Layout
--- @return boolean success Whether the save was successful
function M:save_layout_state(layout)
    if not layout.state then
        vim.notify("No state to save for layout: " .. layout.config.name, vim.log.levels.WARN)
        return false
    end

    local state_path = Config.resolve_path(self, "data://state/layouts/", layout.config.name, ".lua")
    local serialized = "return " .. Serialize.serialize_lua(layout.state)
    local success, err = pcall(function()
        local file = io.open(state_path, "w")
        if file then
            file:write(serialized)
            file:close()
            return true
        else
            error("Could not open file for writing: " .. state_path)
        end
    end)

    if success then
        return true
    else
        vim.notify("Failed to save state for layout: " .. layout.config.name .. " - " .. tostring(err), vim.log.levels.ERROR)
        return false
    end
end


--- Loads a layout's state from disk
--- @param layout_name radar.LayoutName
--- @return table? state The loaded state, or nil if loading failed
function M:load_layout_state(layout_name)
    local state_path = Config.resolve_path(self, "data://state/layouts/", layout_name, ".lua")
    return _load_state(state_path)
    --
    -- if vim.fn.filereadable(state_path) == 0 then
    --     -- No saved state file, return nil to use default
    --     return nil
    -- end
    --
    -- local ok, loaded_state = pcall(dofile, state_path)
    --
    -- if ok and type(loaded_state) == "table" then
    --     return loaded_state
    -- else
    --     vim.notify("Failed to load state for layout: " .. layout_name, vim.log.levels.ERROR)
    --     return nil
    -- end
end


--- Top-level call to the current layout's apply_sizes method. This allows us to set up the global remap in the plugin config
function M:reset_layout_sizes()
    local active_layout = self:get_active_layout()
    assert(active_layout, "active layout nil!")
    active_layout:apply_sizes(self)
end


--- Set current buffers open in layout windows to be the target buffers for the layout
--- Useful in cases of like, switching a file in a buffer (e.g., in test_runner) so that you
--- can preserve keymaps etc
function M:sync_buffers_and_apply_settings()
    print("re applying!")
    local active_layout = self:get_active_layout()
    assert(active_layout, "active layout nil!")

    -- do more than global remaps? this will be enough for now, for test_runner [2025-07-23 Wed 15:51:16]
    -- idk let's see

    -- get the current bufs for each win and sync the layout state
    for page_name, page in pairs(active_layout.pages) do
        if page.config.open_params.how == "hidden" then
            goto continue
        end
        local winnr = page.winnr
        if winnr then
            assert(winnr, "winnr nil for " .. tostring(page_name))
            local open_bufnr = vim.api.nvim_win_get_buf(winnr)
            page.bufnr = open_bufnr

            page:apply_syntax()
            page:apply_remaps(self)
        end
        -- don't need to apply navkey? that seems to still work, and that function is local to Page anyway
        ::continue::
    end

    active_layout:apply_global_remaps(self)
end


--- Display navkeys for all pages with timed floating windows
function M:show_navkeys()
    local active_layout = self:get_active_layout()
    -- uh, idk but this cast does not seem to be working, [2025-07-15 Tue 01:31:21], whatever, bigger fish
    local visible_pages = {} --[=[@as radar.Page[]]=]
    local hidden_pages = {}
    local timeout_ms = 10000

    -- Collect visible and hidden pages from active layout
    if active_layout then
        for _, page in ipairs(active_layout:get_pages()) do
            if page.winnr and vim.api.nvim_win_is_valid(page.winnr) then
                table.insert(visible_pages, page)
            else
                -- Hidden page: part of active layout but no visible window
                table.insert(hidden_pages, {
                    layout = { name = active_layout.config.name }, -- nest here to keep the shape consistent with the visibles
                    page_name = page.config.name,
                    navkey = page.config.navkey
                })
            end
        end
    end

    local float_wins = {}

    -- Create floats for visible pages
    for _, page in ipairs(visible_pages) do
        local content = {
            string.format("%s.%s", page.layout.name, page.config.name),
            string.format("[%s]: %d", page.config.navkey or "", page.winnr)
        }

        local buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, content)

        local float_win = vim.api.nvim_open_win(buf, false, {
            relative = "win",
            win = page.winnr,
            width = math.max(15, math.max(unpack(vim.tbl_map(string.len, content))) + 2),
            height = #content,
            row = 0,
            col = 0,
            style = "minimal",
            border = "rounded"
        })

        table.insert(float_wins, float_win)
    end

    -- Create summary float for hidden pages
    if #hidden_pages > 0 then
        local content = {"=== Hidden Pages ==="}
        for _, page in ipairs(hidden_pages) do
            table.insert(content, string.format("%s.%s %s",
                page.layout.name, page.page_name,
                (page.navkey and "(" .. page.navkey .. ")") or ""
            ))
        end

        local buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, content)

        local float_win = vim.api.nvim_open_win(buf, false, {
            relative = "editor",
            width = math.max(20, math.max(unpack(vim.tbl_map(string.len, content))) + 2),
            height = #content,
            row = 2,
            col = vim.o.columns - 30,
            style = "minimal",
            border = "rounded"
        })

        table.insert(float_wins, float_win)
    end

    -- Set up global 'q' keymap to close all floats (fire once)
    local function close_all_floats()
        for _, win in ipairs(float_wins) do
            if vim.api.nvim_win_is_valid(win) then
                vim.api.nvim_win_close(win, true)
            end
        end
        pcall(vim.keymap.del, "n", "q")
    end
    vim.keymap.set("n", "q", close_all_floats, {
        noremap = true,
        silent = true,
        desc = "Close navkey floats"
    })

    -- Auto-close all floats after timeout and cleanup keymap
    vim.defer_fn(function()
        close_all_floats()
    end, timeout_ms)
end


return M
