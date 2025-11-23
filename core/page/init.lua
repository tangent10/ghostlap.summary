local PageHandler = require("ghostlap.radar.page.handler")
local Buffer = require("ghostlap.radar.ui.buffer")
local Window = require("ghostlap.radar.ui.window")
local Config = require("ghostlap.radar.config")


--- @alias radar.RenderHow "file"|"derived"


--- @class radar.PageConfig
--- @field name string the name of the page
--- @field navkey? string key to assign to "jump to win" (used as `{$CONFIG.jumpleader}{$KEY}` -- by default, jumpleader is `<leader>a`)
--- @field sequence number the order in which the page is rendered
--- @field handler_path? string
--- @field open_params radar.OpenParams the configuration used when opening the page's window
--- @field window_options radar.vim.WindowOptions window options for the page
--- @field buffer_options radar.vim.BufferOptions buffer options for the page
--- @field float_config? radar.vim.FloatConfig the configuration for a floating page, required if { open_how = "float" }
--- @field create_buf_options? radar.vim.CreateBufOptions {listed, scratch, persistence}
--- @field remaps? radar.Remap[] persistent remaps for the page
--- @field syntax? radar.Syntax[] idiomatic syntax groups to apply to the page
--- @field default_state? table the default state to initialize the page with


--- @class radar.PageLattice
--- @field text {lines: string[], ref_nodes: table[]}[]
--- @field nodes table[]
local PL = {}

--- @return radar.PageLattice
function PL.new()
    local self = {
        text = {
            lines = {},
            line_counts = {},
            ref_nodes = {}
        },
        nodes = {}
    }

    return setmetatable(self, {__index = PL})
end

function PL:lines()
    local lines = {}
    for _, tx in ipairs(self.text) do
        for _, line in ipairs(tx.lines) do
            table.insert(lines, line)
        end
    end
    return lines
end

function PL:ref_nodes()
    local ref_nodes = {}
    for _, tx in ipairs(self.text) do
        for _, line in ipairs(tx.ref_nodes) do
            table.insert(ref_nodes, line)
        end
    end
    return ref_nodes
end


--- @param lines string[]
--- @param nodes table[]
function PL:addlines(lines, nodes)
    if #nodes == 0 and next(nodes) then
        error(string.format("nodes must be a table[] but got : %s", vim.inspect(nodes, {newline=""})))
    end
    table.insert(self.text, {
        lines = lines,
        line_counts = #lines,
        ref_nodes = nodes,
    })
end

--- Get the node at a specific line number
--- @param line_num number
--- @return table? node
function PL:node_at_line(line_num)
    local current_line = 0

    for _, tx in ipairs(self.text) do
        local segment_lines = #tx.lines
        if line_num <= current_line + segment_lines then
            -- Line is in this text segment
            local line_offset = line_num - current_line
            -- For now, return first node in segment
            -- TODO: Handle multi-node segments better
            return tx.ref_nodes[1]
        end
        current_line = current_line + segment_lines
    end

    return nil
end

--- Get line range for a node
--- @param node table
--- @return number? start_line
--- @return number? end_line
function PL:lines_for_node(node)
    local current_line = 0

    for _, tx in ipairs(self.text) do
        local segment_lines = #tx.lines

        -- Check if this segment contains the node
        for _, ref_node in ipairs(tx.ref_nodes) do
            if ref_node == node then
                return current_line + 1, current_line + segment_lines
            end
        end

        current_line = current_line + segment_lines
    end

    return nil, nil
end

--- Clear all text and nodes
function PL:clear()
    self.text = {}
    self.nodes = {}
end


--- @class radar.Page
--- @field config radar.PageConfig static configuration for the page
--- @field layout? {name: string, type: string} info about the page's layout, if it is attached to one
--- @field winnr? number the page's window id in vim
--- @field bufnr? number the page's buffer id in vim
--- @field state table the page's state data
--- @field handler radar.PageHandler
--- @field lattice radar.PageLattice
local M = {}


--- create a stateful Page
--- @param state radar.State
--- @param config radar.PageConfig
--- @param layout {name: string, type: string}
--- @return radar.Page
function M.new(state, config, layout)
    local self = {
        config = {
            name = config.name,
            handler_path = config.handler_path,
            navkey = config.navkey,
            sequence = config.sequence,
            open_params = config.open_params,
            window_options = config.window_options,
            buffer_options = config.buffer_options,
            float_config = config.float_config,
            create_buf_options = config.create_buf_options or { listed = true, scratch = false, persistence = "persistent" },
            remaps = config.remaps or {},
            syntax = config.syntax or {},
            default_state = config.default_state or {},
        },
        layout = layout,
        winnr = nil,
        bufnr = nil,
        state = state:load_page_state(layout.name, config.name) or vim.deepcopy(config.default_state or {}),
        lattice = PL.new(),
    }

    self.handler = (self.config.handler_path and require(self.config.handler_path)) or PageHandler.create()
    self.handler.handler_path = self.config.handler_path -- set here purely for diagnostic info

    setmetatable(self, {__index = M})
    return self
end


--- wrapper for getting buffer lines with common defaults
--- @param self radar.Page
--- @param opts? {start_idx?: number, end_idx?: number, strict_indexing?: boolean}
--- @return string[]
function M:get_lines(opts)
    if not self.bufnr then
        return {}
    end

    return Buffer.get_lines(self.bufnr, opts)
end


--- Get buffer content string with common defaults
--- @param opts? {start_idx: number, end_idx: number, strict_indexing: boolean} Options
--- @return string The buffer lines
function M:get_content(opts)
    local lines = self:get_lines(opts)
    return table.concat(lines, "\n")
end


--- wrapper for setting buffer lines with common defaults
--- @param self radar.Page
--- @param lines string[]
--- @param opts? table
--- @return nil
function M:set_lines(lines, opts)
    if not self.bufnr then
        vim.notify(string.format("Page:set_lines -> no bufnr for page %s", self.config.name))
        return {}
    end
    return Buffer.set_lines(self.bufnr, lines, opts)
end


--- Write the page's buffer contents to file
--- @param self radar.Page
--- @param opts? {file_path?: string, force?: boolean}
--- @return boolean success/failure
function M:write(opts)
    if not self.bufnr then
        vim.notify(string.format("page:write -> no bufnr for page %s", self.config.name))
        return false
    end

    opts = opts or {}

    if not self.config.open_params.render or self.config.open_params.render ~= "derived" then
        return Buffer.write(self.bufnr, opts)
    end

    -- so, in writing this up with claude, it gave me options for "write" functions
    -- in the case of a derived page, for both checking page.handler.write -- which doesn't exist btw --
    -- and for providing a default write option
    -- it's an intriguing idea, but i'm not sure it's needed
    -- the main use case i'd see for this is like if i want to easily/programmatically snapshot
    -- some content in a derived buffer, but i'm just not going to add complication here
    -- because i'm introducing this function so that i can write the buffers after running
    -- init_day and then i don't have to :write them all individually, and the correct notions
    -- get pinned/saved per page-file so that if i close + reopen, i don't have to re-run init_day
    return false
end


local function apply_navkey(page)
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


--- open the page
--- @param self radar.Page
--- @param state radar.State
--- @return nil
function M:open(state)
    self.handler.init(state, self)
    -- self:load_state(state)

    Window.open_window(self, state)

    self:render(state)
    self:apply_syntax()
    self:apply_remaps(state)
    apply_navkey(self)

    -- ignore events so that we don't re-render too many times and make it super lagggggy
    -- so far [2025-07-15 Tue 18:46:01], just added, but so far not seeing any issues with opts not being set, etc.
    vim.api.nvim_set_option_value("eventignore", "all", {scope="global"})
    Window.apply_options(self)
    vim.api.nvim_set_option_value("eventignore", "", {scope="global"})

    Buffer.setup_buffer_persistence(self)

    self.handler.on_open(state, self)
end


--- render the page content
--- @param state radar.State
--- @return nil
function M:render(state)
    local render = self.config.open_params.render
    if render == "derived" then
        if self.handler and self.handler.render then
            local lines = self.handler.render(state, self)
            if lines and #lines > 0 then
                self:set_lines(lines)
            end
        else
            vim.notify("no handler or render function available for page: " .. self.config.name, vim.log.levels.ERROR)
        end
    else
        -- For file mode (render == nil), we simply let the buffer edit the file directly
        -- No rendering needed - the file content is already loaded by Window.open_window
        -- This allows direct file editing without overwriting content
    end
end


--- apply syntax highlighting to the page
--- @return nil
function M:apply_syntax()
    local syntaxes = self.config.syntax or {}
    if #syntaxes > 0 then
        vim.api.nvim_buf_clear_namespace(self.bufnr, 0, 0, -1)
        vim.cmd("syntax clear")
    end

    for _, syntax in ipairs(syntaxes) do
        local highlight_cmd = "highlight def " .. syntax.name .. " "
        if syntax.term_colors then
            if syntax.term_colors.ctermfg then
                highlight_cmd = highlight_cmd .. "ctermfg=" .. syntax.term_colors.ctermfg .. " "
            end
            if syntax.term_colors.ctermbg then
                highlight_cmd = highlight_cmd .. "ctermbg=" .. syntax.term_colors.ctermbg .. " "
            end
        end

        if syntax.gui_colors and syntax.gui_colors.fg then
            highlight_cmd = highlight_cmd .. "guifg=" .. syntax.gui_colors.fg .. " "
        end
        if syntax.gui_colors and syntax.gui_colors.bg then
            highlight_cmd = highlight_cmd .. "guibg=" .. syntax.gui_colors.bg .. " "
        end

        local syntax_cmd = "syntax match " .. syntax.name .. " /" .. syntax.match .. "/"
        if not highlight_cmd:match("^highlight def " .. syntax.name .. " $") then
            vim.cmd(highlight_cmd)
        end
        vim.cmd(syntax_cmd)
    end
end


--- apply remaps to the page
--- @param state radar.State
--- @return nil
function M:apply_remaps(state)
    local remaps = self.config.remaps or {}

    -- Add default <C-s> mapping for saving page state
    vim.keymap.set("n", "<C-s>", function()
        self:save_state(state)
    end, {
        buffer = self.bufnr,
        noremap = true,
        silent = true,
        desc = "Save page state"
    })



    for _, remap in ipairs(remaps) do
        local opts_config = remap.opts or {}
        local opts = {
            buffer = self.bufnr,
            noremap = (opts_config.noremap ~= nil and opts_config.noremap) or true,
            silent =  (opts_config.silent ~= nil and opts_config.silent) or true,
            desc = opts_config.desc or ""
        }
        if remap.rhs then
            vim.keymap.set(remap.mode, remap.lhs, remap.rhs, opts)
        elseif remap.handler_func then
            vim.keymap.set(remap.mode, remap.lhs, function()
                local handler_args = remap.handler_args or {}
                self.handler[remap.handler_func](state, self, unpack(handler_args))
            end, opts)
        else
            error(string.format("invalid remap, must have one of `rhs` or `handler_func`: %s", vim.inspect(remap)))
        end
    end
end


-- not sure where this was supposed to go or do, but don't know if i want to delete yet
-- --- loads the page's handler
-- --- @param state radar.State
-- --- @param page radar.Page
-- --- @return radar.PageHandler
-- function M.load_handler(state, page)
--     if not page.config.handler_path then
--         return PageHandler.create()
--     end
--
--     -- Resolve the handler path using Config.resolve_path
--     -- This will handle builtin:// paths properly with our new logic
--     local handler_path = Config.resolve_path(state, page.config.handler_path)
--
--     local ok, handler = pcall(dofile, handler_path)
--     if ok and handler then
--         if handler.init then
--             handler.init(state, page)
--         end
--         handler.handler_path = handler_path
--         return handler
--     else
--         vim.notify("failed to load handler: " .. handler_path .. "\n---" .. vim.inspect(handler), vim.log.levels.ERROR)
--         return PageHandler.create(handler_path)
--     end
-- end


--- Save the page state to disk
--- @param self radar.Page
--- @param state radar.State The state object
--- @return boolean success Whether the save was successful
function M:save_state(state)
    -- Call the on_save handler
    self.handler.on_save(state, self)

    -- Save the state
    local success = state:save_page_state(self)

    return success
end


--- Load the page state from disk
--- @param self radar.Page
--- @param state radar.State The state object
--- @return boolean success Whether the load was successful
function M:load_state(state)
    -- Load the state
    local loaded_state = state:load_page_state(self.layout.name, self.config.name) or self.config.default_state

    if loaded_state then
        -- Update the page state
        self.state = loaded_state

        return true
    end

    return false
end


--- Update the page state
--- @param self radar.Page
--- @param state radar.State The state object
--- @param updates table Table of updates to apply to state
--- @return nil
function M:update_state(state, updates)
    if not self.state then
        self.state = {}
    end

    -- Apply updates to state
    for k, v in pairs(updates) do
        self.state[k] = v
    end

    -- Re-render if the page has a buffer
    if self.bufnr and vim.api.nvim_buf_is_valid(self.bufnr) then
        self:render(state)
    end
end




--- close the page
--- @param self radar.Page
--- @param state radar.State
--- @param opts? {force: boolean, delete_buffer: boolean, save_state: boolean} Options for closing the page
--- @return nil
function M:close(state, opts)
    opts = opts or {}


    -- Call on_close handler
    self.handler.on_close(state, self)

    -- Determine if we should delete the buffer based on persistence settings
    local delete_buffer = Buffer.should_delete_on_close(self, opts)

    -- Close the window first
    Window.close_window(self, opts)

    -- Handle buffer cleanup if needed
    if delete_buffer and self.bufnr and vim.api.nvim_buf_is_valid(self.bufnr) then
        -- Check if buffer is modified and user didn't force close
        if not opts.force and vim.api.nvim_get_option_value("modified", { buf = self.bufnr }) then
            vim.notify("Buffer has unsaved changes. Use force=true to close anyway.", vim.log.levels.WARN)
            return
        end

        -- Clean up the buffer and clear reference
        Buffer.cleanup_buffer(self.bufnr, opts.force)
        self.bufnr = nil
    elseif self.bufnr and vim.api.nvim_buf_is_valid(self.bufnr) then
        -- If we're keeping the buffer, set up lifecycle management
        Buffer.setup_buffer_persistence(self)
    end
end


return M
