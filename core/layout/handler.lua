--- @class radar.LayoutHandler
--- @field handler_path? string Path to this handler
--- @field page_handlers table<string, radar.PageHandler> Map of page name to page handler
local M = {}

--- Create a new layout handler
--- @param handler_path? string Optional path to associate with this handler
--- @return radar.LayoutHandler
function M.create(handler_path)
    local handler = {
        -- Common handler properties
        handler_path = handler_path,

        -- Handler for page communication
        page_handlers = {},
    }

    -- Set up the metatable to inherit methods from M
    setmetatable(handler, { __index = M })

    return handler
end

--- Register a page handler with the layout handler
--- @param name string The name of the page
--- @param handler radar.PageHandler The page handler
function M:register_page_handler(name, handler)
    self.page_handlers[name] = handler
end

--- Get a page handler by name
--- @param name string The name of the page
--- @return radar.PageHandler?
function M:get_page_handler(name)
    return self.page_handlers[name]
end

--- Initialize the layout
--- @param state radar.State The state object
--- @param layout radar.Layout The layout being initialized
function M.init(state, layout)
    -- Default implementation does nothing
end

--- Called when the layout is created
--- @param state radar.State The state object
--- @param layout radar.Layout The layout being created
function M.on_create(state, layout)
    -- Default implementation does nothing
end

--- Called when the layout is loaded (actually opened, not just the data loaded)
--- @param state radar.State The state object
--- @param layout radar.Layout The layout being loaded
function M.on_loaded(state, layout)
    -- Default implementation does nothing
end

--- Called before the layout is closed
--- @param state radar.State The state object
--- @param layout radar.Layout The layout being closed
function M.on_close(state, layout)
    -- Default implementation does nothing
end

return M
