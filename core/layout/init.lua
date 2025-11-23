local Page = require("ghostlap.radar.page")
local LayoutHandler = require("ghostlap.radar.layout.handler")


--- @class radar.LayoutPageSize
--- @field page_name string
--- @field height? number
--- @field width? number


--- @class radar.LayoutHelpSection
--- @field title string
--- @field contents string[]


--- @class radar.LayoutHelpInfo
--- @field title? string
--- @field description? string
--- @field remaps? table<string,string>
--- @field sections table<string, radar.LayoutHelpSection>
--- @field examples? string[]


--- @class radar.LayoutConfig
--- @field name string the name of the layout
--- @field description? string a helpful description of the layout
--- @field layout_type "base"|"overlay" a base layout replaces all open layouts, an overlay can be displayed on top of the current layout (for menus and similar)
--- @field start_page? string the page to start focus on. if nil, the last page defined in `pages` will be the current win upon opening
--- @field handler_path? string path to the layout handler module, resolved with Config.resolve_path()
--- @field pages table<string, radar.PageConfig> the pages that belong to the layout
--- @field sizes? radar.LayoutPageSize[] sizes for each page, applied in order. so the sequence here is very important.
--- @field remaps? radar.Remap[] global remaps to apply to the layout
--- @field default_state? table layout state
--- @field help radar.LayoutHelpInfo


--- @class radar.Layout
--- @field pages table<string, radar.Page> the pages that belong to the layout (typed associative table) <- adding table type, don't know! (breaks typing?)
--- @field state table the state of the layout, persisted between sessions
--- @field handler radar.LayoutHandler the handler for this layout
--- @field config radar.LayoutConfig
local M = {}


--- Layout ctor. note: pages will be instantiated here, so while you could pass in full Page objects, these should generally (always?) be PageConfig data tables
--- @param state radar.State
--- @param config radar.LayoutConfig uses a layout config, typically from a data file
--- @return radar.Layout
function M.new(state, config)

    -- First create the layout instance
    local self = {
        pages = {},
        state = state:load_layout_state(config.name) or config.default_state or {},
        config = {
            name = config.name,
            description = config.description or "",
            layout_type = config.layout_type,
            start_page = config.start_page,
            sizes = config.sizes or {},
            remaps = config.remaps or {},
            handler_path = config.handler_path,
            default_state = config.default_state or {},
            pages = config.pages, -- Store the original page configs, a bit redundant but shouldn't be too heavy. build better filters if this is noisy. [2025-05-19 Mon 15:56:31] i hope i don't regret this
        }
    }


    self.handler = (config.handler_path and require(config.handler_path)) or LayoutHandler.create()

    local layout_info = {
        name = self.config.name,
        type = self.config.layout_type
    }
    for k, page_config in pairs(config.pages) do
        self.pages[k] = Page.new(state, page_config, layout_info)
    end

    setmetatable(self, { __index = M })
    return self
end


--- open me
--- @param self radar.Layout
--- @param state radar.State
function M:open(state)
    self.handler.init(state, self)

    -- open all pages
    for _, page in ipairs(self:get_pages()) do
        -- Register page handler with layout handler for inter-page communication
        if page.handler then
            self.handler:register_page_handler(page.config.name, page.handler)
        end

        page:open(state)
    end

    self:apply_sizes(state)

    self:apply_global_remaps(state)

    if self.config.start_page then
        -- set focus to start_page
        local start_page = state:get_page(self, self.config.start_page)
        local winnr = start_page and start_page.winnr
        assert(winnr, "winnr nil for start page: " .. self.config.start_page)
        vim.api.nvim_set_current_win(winnr)
    end

    -- run on_loaded event
    self.handler.on_loaded(state, self)
end


--- @param self radar.Layout
--- @param state radar.State
function M:close(state)
    self.handler.on_close(state, self)

    for _, page in ipairs(self:get_pages()) do
        page:close(state)
    end

end


--- after initializing the layout, set page sizes
--- i've found that it's cleanest to do this as the final step
--- @param self radar.Layout
--- @param state radar.State
function M:apply_sizes(state)
    local sizes = self.config.sizes or {}
    for _, size in ipairs(sizes) do
        local page = state:get_page(self, size.page_name)
        assert(page, "invalid page name for size: " .. vim.inspect(size))
        if page.config.open_params.how ~= "hidden" then
            assert(page.winnr, "page.winnr nil for size: " .. vim.inspect(size))
            if size.width then
                vim.api.nvim_win_set_width(page.winnr, math.floor(vim.o.columns * size.width / 100))
            end
            if size.height then
                vim.api.nvim_win_set_height(page.winnr, math.floor(vim.o.lines * size.height / 100))
            end
        end
    end
end


--- Apply layout-wide remaps - buffer-local to pages in the layout
--- @param self radar.Layout
--- @param state radar.State
function M:apply_global_remaps(state)
    -- Get all active buffers for pages in this layout
    local buffers = {}
    for _, page in ipairs(self:get_pages()) do
        if page.bufnr and vim.api.nvim_buf_is_valid(page.bufnr) then
            table.insert(buffers, page.bufnr)
        end
    end

    -- If no valid buffers, nothing to do
    if #buffers == 0 then
        return
    end

    -- For each buffer, apply layout-specific keymaps
    for _, bufnr in ipairs(buffers) do
        -- Ctrl+S to save all state (buffer-local)
        vim.keymap.set("n", "<C-s>", function()
            -- Save layout state
            self:save_state(state)

            -- Save all page states in this layout
            for _, page in ipairs(self:get_pages()) do
                page:save_state(state)
            end

            vim.notify("Layout state saved: " .. self.config.name, vim.log.levels.INFO)
        end, {
            buffer = bufnr,
            noremap = true,
            silent = true,
            desc = "Save layout and page states"
        })
    end

    -- Apply any custom remaps defined for this layout - also buffer-local
    for _, remap in ipairs(self.config.remaps) do
        for _, bufnr in ipairs(buffers) do
            local opts = {
                buffer = bufnr,  -- Make buffer-local
                noremap = (remap.opts and remap.opts.noremap ~= nil) and remap.opts.noremap or true,
                silent = (remap.opts and remap.opts.silent ~= nil) and remap.opts.silent or true,
                desc = (remap.opts and remap.opts.desc) or ""
            }

            if remap.handler_func then
                vim.keymap.set(remap.mode, remap.lhs, function()
                    local handler_args = remap.handler_args or {}
                    self.handler[remap.handler_func](state, self, unpack(handler_args))
                end, opts)
            elseif remap.rhs then
                vim.keymap.set(remap.mode, remap.lhs, remap.rhs, opts)
            end
        end
    end
end


--- Render pages
--- @param self radar.Layout
--- @param state radar.State
--- @param page_names? string[] page names to render, or nil for all
function M:render(state, page_names)
    if page_names then
        for _, name in ipairs(page_names) do
            local page = self.pages[name]
            page:render(state)
        end
    else
        for _, page in pairs(self.pages) do
            page:render(state)
        end
    end
end


--- Save the layout's state to disk
--- @param self radar.Layout
--- @param state radar.State
--- @return boolean success Whether the save was successful
function M:save_state(state)
    return state:save_layout_state(self)
end


--- Load the layout's state from disk
--- @param self radar.Layout
--- @param state radar.State
--- @return table state The loaded state
function M:load_state(state)
    local loaded_state = state:load_layout_state(self.config.name)
    if loaded_state then
        self.state = loaded_state
    end
    return self.state
end


--- Update the layout's state
--- @param self radar.Layout
--- @param update_table table
--- @return boolean success Whether the update was successful
function M:update_state(update_table)
    if not self.state then
        self.state = {}
    end

    for k, v in pairs(update_table) do
        self.state[k] = v
    end

    return true
end


--- Get the layout's state with proper typing
--- @param self radar.Layout
--- @return table
function M:get_state()
    return self.state
end


--- Get an env entry/key/value if state.env exists
--- @param self radar.Layout
--- @param key? any
--- @param opts? table
--- @return any
function M:env(key, opts)
    -- TODO: get rid of old :env() calls
    return self:getenv(key, opts)
end

--- Get an env entry/key/value if state.env exists
--- @param self radar.Layout
--- @param key? any
--- @param opts? table
--- @return any
function M:getenv(key, opts)
    opts = opts or { shape = "value" }

    -- and okay [2025-09-04 Thu 16:34:32] i will commit here and now that layout.env tables should be kvp[] lists
    -- i suppose this makes sense with our current themes, kvps[] however we started this adventure/debacle
    local layout_env = (self.state and self.state.env) or {}
    if not key then
        return layout_env
    end

    local result
    for _, kvp in ipairs(layout_env) do
        if kvp.key == key then
            result = kvp
        end
    end

    if not result then
        return
    end


    if opts.shape == "value" then
        return result.value
    elseif opts.shape == "entry" then
        return result
    elseif opts.shape == "key" then
        return result.key
    else
        error(string.format("unknown shape in opts! %s", opts))
    end
end


--- Get an env entry/key/value if state.env exists
--- @param self radar.Layout
--- @param key? any
function M:setenv(key, value)
    local layout_env = (self.state and self.state.env) or {}
    for _, kvp in ipairs(layout_env) do
        if kvp.key == key then
            kvp.value = value
            return
        end
    end

    table.insert(layout_env, {key = key, value = value})
end


-- debugging/diagnostics stuff
--- @param self radar.Layout
--- @return string[]
function M:get_page_names()
    local names = {}

    for _, page in pairs(self.pages) do
        table.insert(names, page.config.name)
    end

    return names
end


--- Get pages in sequence order for iteration
--- @return radar.Page[]
function M:get_pages()
    local ordered = {}
    for _, page in pairs(self.pages) do
        ordered[page.config.sequence] = page
    end
    return ordered
end


--- Get the active page based on current cursor position
--- @param self radar.Layout
--- @return radar.Page|nil
function M:get_active_page()
    local current_buf_name = vim.api.nvim_buf_get_name(0)

    for _, page in pairs(self.pages) do
        if page.bufnr and vim.api.nvim_buf_get_name(page.bufnr) == current_buf_name then
            return page
        end
    end

    return nil
end


return M
