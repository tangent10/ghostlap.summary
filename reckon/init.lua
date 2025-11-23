local Handler = require("ghostlap.radar.layout.handler")
local db = require("ghostlap.radar.layouts.reckon.db")
local Config = require("ghostlap.radar.config")
local Toggle = require("ghostlap.radar.layouts.reckon.modules.utils.toggle")
local Window = require("ghostlap.radar.ui.window")

--- @class radar.ReckonLayoutState
--- @field console_mode "lua"|"env"
--- @field notes_mode "notes"|"output"
--- @field env table
--- @field db_file_path string

--  TODO: move these to individual pages probably [2025-07-15 Tue 16:08:45]
--- Concrete page subclasses for reckon layout
--- @class radar.ReckonOverviewPage : radar.Page
--- @field state radar.ReckonOverviewPageState

--- @class radar.ReckonNotesPage : radar.Page
--- @field state radar.ReckonNotesPageState
--- @field handler radar.ReckonNotesPageHandler

--- @class radar.ReckonOutputPage : radar.Page
--- @field state radar.ReckonOutputPageState

--- @class radar.ReckonConsoleLuaPage : radar.Page
--- @field state radar.ReckonConsoleLuaPageState

--- @class radar.ReckonConsoleEnvPage : radar.Page
--- @field state radar.ReckonConsoleEnvPageState

--- @class radar.ReckonAgendaPage : radar.Page
--- @field state radar.ReckonAgendaPageState


--- @class radar.ReckonDataPage : radar.Page
--- @field state radar.ReckonDataPageState


--- @class radar.ReckonPages
--- @field overview radar.ReckonOverviewPage
--- @field notes radar.ReckonNotesPage
--- @field output radar.ReckonOutputPage
--- @field console_lua radar.ReckonConsoleLuaPage
--- @field console_env radar.ReckonConsoleEnvPage
--- @field agenda radar.ReckonAgendaPage
--- @field data radar.ReckonDataPage

--- @class radar.ReckonLayout : radar.Layout
--- @field state radar.ReckonLayoutState
--- @field pages radar.ReckonPages
--- @field handler radar.ReckonLayoutHandler

--- @class radar.ReckonLayoutHandler : radar.LayoutHandler
local M = Handler.create()


M.PAGES = {
    DATA        = "data",
    OVERVIEW    = "overview",
    NOTES       = "notes",
    OUTPUT      = "output",
    CONSOLE_LUA = "console.lua",
    CONSOLE_ENV = "console.env",
    CONSOLE_DSL = "console.dsl",
    AGENDA      = "agenda",
}


--- Reapply navkey mapping for a page
--- @param page radar.Page
local function reapply_navkey(page)
    local navkey = page.config.navkey
    if not navkey then return end

    -- Only set navkey if page has a valid window
    if not page.winnr or not vim.api.nvim_win_is_valid(page.winnr) then
        return
    end

    vim.keymap.set("n", "<leader>a" .. navkey, function()
        if page.winnr and vim.api.nvim_win_is_valid(page.winnr) then
            vim.api.nvim_set_current_win(page.winnr)
        end
    end, {
        noremap = true,
        silent = true,
        desc = string.format("navkey-jump to page %s [#%s]", page.config.name, page.winnr)
    })
end


--- Initialize the reckon layout
--- @param state radar.State
--- @param layout radar.ReckonLayout
function M.init(state, layout)
    -- Ensure reckon directory exists
    local reckon_dir = Config.resolve_path(state, "files://reckon")
    vim.fn.mkdir(reckon_dir, "p")

    -- Store database file path in layout state
    layout.state.db_file_path = Config.resolve_path(state, "data://state/layouts/reckon/reckon.db")

    -- Initialize layout state with saved values or defaults
    layout.state.console_mode = layout.state.console_mode or "lua"
    layout.state.notes_mode = layout.state.notes_mode or "notes"

    -- Find page configs by name in the layout's pages
    local notes_config, output_config, lua_config, env_config
    for _, page in ipairs(layout:get_pages()) do
        if page.config.name == M.PAGES.NOTES then
            notes_config = page.config
        elseif page.config.name == M.PAGES.OUTPUT then
            output_config = page.config
        elseif page.config.name == M.PAGES.CONSOLE_LUA then
            lua_config = page.config
        elseif page.config.name == M.PAGES.CONSOLE_ENV then
            env_config = page.config
        end
    end

    -- Adjust opening based on saved state
    if layout.state.notes_mode == "output" and notes_config and output_config then
        notes_config.open_params.how = "hidden"
        output_config.open_params.how = "vnew"
        -- Update start page since we're hiding the default start page
        layout.config.start_page = M.PAGES.OUTPUT
    end

    if layout.state.console_mode == "env" and lua_config and env_config then
        lua_config.open_params.how = "hidden"
        env_config.open_params.how = "new"
    end

end


--- Show a specific console mode
--- @param state radar.State
--- @param layout radar.ReckonLayout
--- @param target_mode "lua"|"env"          -- |"dsl"
function M._show_console_mode(state, layout, target_mode)
    local lua_page = state.layouts.reckon.pages.console_lua
    local env_page = state.layouts.reckon.pages.console_env

    -- Find which page currently has a window open
    local current_window = nil
    --- @type radar.Page
    local current_page

    for _, page in ipairs({lua_page, env_page}) do
        if page and page.winnr and vim.api.nvim_win_is_valid(page.winnr) then
            current_window = page.winnr
            current_page = page
            break
        end
    end

    local target_page = nil
    if target_mode == "lua" then
        target_page = lua_page
    elseif target_mode == "env" then
        target_page = env_page
    end

    if not target_page then
        return
    end

    if current_window and current_page ~= target_page then
        -- Switch the buffer in the existing window
        local file_path = Config.resolve_path(state, target_page.config.open_params.file_path)
        vim.api.nvim_set_current_win(current_window)
        vim.cmd("edit " .. vim.fn.fnameescape(file_path))

        current_page.winnr = nil
        -- Keep bufnr - buffer still exists, just not visible

        target_page.winnr = current_window
        target_page.bufnr = vim.api.nvim_get_current_buf()

        for opt, value in pairs(target_page.config.buffer_options or {}) do
            vim.api.nvim_set_option_value(opt, value, { buf = target_page.bufnr })
        end

        for opt, value in pairs(target_page.config.window_options or {}) do
            vim.api.nvim_set_option_value(opt, value, { win = target_page.winnr })
        end

        -- Set up option tracking for the newly active page
        Window.setup_option_tracking(target_page, state)

        reapply_navkey(target_page)
    elseif not current_window then
        target_page:open(state)
    end
end


--- Show a specific notes mode
--- @param state radar.State
--- @param layout radar.ReckonLayout
--- @param target_mode "notes"|"output"
function M._show_notes_mode(state, layout, target_mode)
    local notes_page = state.layouts.reckon.pages.notes
    local output_page = state.layouts.reckon.pages.output

    -- Find which page currently has a window open
    local current_window = nil
    local current_page = nil

    if notes_page and notes_page.winnr and vim.api.nvim_win_is_valid(notes_page.winnr) then
        current_window = notes_page.winnr
        current_page = notes_page
    elseif output_page and output_page.winnr and vim.api.nvim_win_is_valid(output_page.winnr) then
        current_window = output_page.winnr
        current_page = output_page
    end

    -- Determine target page
    local target_page = nil
    if target_mode == "notes" then
        target_page = notes_page
    elseif target_mode == "output" then
        target_page = output_page
    end

    if not target_page then
        return
    end

    if current_window and current_page ~= target_page then
        -- Switch the buffer in the existing window
        local file_path = Config.resolve_path(state, target_page.config.open_params.file_path)

        -- Set the current window and edit the new file
        vim.api.nvim_set_current_win(current_window)
        vim.cmd("edit " .. vim.fn.fnameescape(file_path))

        -- Update the page references - old page loses window
        current_page.winnr = nil
        -- Keep bufnr - buffer still exists, just not visible

        -- New page gets the window
        target_page.winnr = current_window
        target_page.bufnr = vim.api.nvim_get_current_buf()

        -- Apply target page configuration
        for opt, value in pairs(target_page.config.buffer_options or {}) do
            vim.api.nvim_set_option_value(opt, value, { buf = target_page.bufnr })
        end

        for opt, value in pairs(target_page.config.window_options or {}) do
            vim.api.nvim_set_option_value(opt, value, { win = target_page.winnr })
        end

        -- Set up option tracking for the newly active page
        Window.setup_option_tracking(target_page, state)

        -- Reapply remaps for the new buffer
        target_page:apply_remaps(state)

        -- Reapply navkey for the new active page
        reapply_navkey(target_page)
    elseif not current_window then
        -- No window open, open the target page normally
        target_page:open(state)
    end
    -- If current_page == target_page, we're already showing the right mode
end


-- note: the individual page handlers call through to these layout level handlers
--- Cycle console mode forward
--- @param state radar.State
--- @param layout radar.ReckonLayout
function M.cycle_console_mode(state, layout)
    local modes = { "lua", "env" } -- , "dsl" }
    local current_mode = layout.state.console_mode or "lua"

    local current_idx = 1
    for i, mode in ipairs(modes) do
        if mode == current_mode then
            current_idx = i
            break
        end
    end

    local next_idx = (current_idx % #modes) + 1
    local new_mode = modes[next_idx]

    layout.state.console_mode = new_mode

    M._show_console_mode(state, layout, new_mode)
    vim.notify("Console mode: " .. new_mode:upper())
end

--- Cycle console mode backward
--- @param state radar.State
--- @param layout radar.ReckonLayout
function M.cycle_console_mode_reverse(state, layout)
    local modes = { "lua", "env" } -- , "dsl" }
    local current_mode = layout.state.console_mode or "lua"

    local current_idx = 1
    for i, mode in ipairs(modes) do
        if mode == current_mode then
            current_idx = i
            break
        end
    end

    local prev_idx = ((current_idx - 2) % #modes) + 1
    local new_mode = modes[prev_idx]

    layout.state.console_mode = new_mode

    M._show_console_mode(state, layout, new_mode)
    vim.notify("Console mode: " .. new_mode:upper())
end


--- Cycle notes mode forward
--- @param state radar.State
--- @param layout radar.ReckonLayout
function M.cycle_notes_mode(state, layout)
    local modes = { "notes", "output" }
    local current_mode = layout.state.notes_mode or "notes"

    local current_idx = 1
    for i, mode in ipairs(modes) do
        if mode == current_mode then
            current_idx = i
            break
        end
    end

    local next_idx = (current_idx % #modes) + 1
    local new_mode = modes[next_idx]

    layout.state.notes_mode = new_mode

    M._show_notes_mode(state, layout, new_mode)
    vim.notify("Notes mode: " .. new_mode:upper())
end

--- Cycle notes mode backward
--- @param state radar.State
--- @param layout radar.ReckonLayout
function M.cycle_notes_mode_reverse(state, layout)
    local modes = { "notes", "output" }
    local current_mode = layout.state.notes_mode or "notes"

    local current_idx = 1
    for i, mode in ipairs(modes) do
        if mode == current_mode then
            current_idx = i
            break
        end
    end

    local prev_idx = ((current_idx - 2) % #modes) + 1
    local new_mode = modes[prev_idx]

    layout.state.notes_mode = new_mode

    M._show_notes_mode(state, layout, new_mode)
    vim.notify("Notes mode: " .. new_mode:upper())
end


--- Toggle symbols (todo/boolean) on the current line
--- @param state radar.State
--- @param layout radar.ReckonLayout
--- @param reverse? boolean If true, cycle backwards
function M.toggle_line_symbol(state, layout, reverse)
    -- feels weird to have the top-level layout handler take a dependency on a module
    -- ... i think? it is a module and not a page, and modules are arguably higher-level
    -- but w/e, just replicate the todo map here
    -- (you might want to add an "under-cursor" detection so you could have like {true, false, false} or w/e but idc right now)

    local line = vim.api.nvim_get_current_line()
    local new_line, message = Toggle.toggle_line(line, reverse)

    if new_line then
        vim.api.nvim_set_current_line(new_line)
    elseif message then
        vim.notify(message, vim.log.levels.WARN)
    end
end


return M
