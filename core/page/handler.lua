--- @class radar.PageHandler
--- @field handler_path? string the path of the handler.lua script, relative to Config.data_root
--- @field init fun(state: radar.State, page: radar.Page) initialize handler and setup initial state
--- @field on_open fun(state: radar.State, page: radar.Page) runs after window/buffer is created, setup keymaps/options/etc
--- @field render fun(state: radar.State, page: radar.Page): string[]? render the page content (for derived pages) and perform post-render setup
--- @field on_save fun(state: radar.State, page: radar.Page) runs before saving state, prepare data for persistence
--- @field on_close fun(state: radar.State, page: radar.Page) runs before closing the page, perform cleanup
--- @field save fun(state: radar.State, page: radar.Page) save the page data (rarely overridden)
--- @field load fun(state: radar.State, page: radar.Page) load the page data (rarely overridden)
local M = {}


--- Default method implementations
local default_methods = {
    -- Core lifecycle methods
    init = function(state, page) end,
    on_open = function(state, page) end,
    render = function(state, page) return {} end,
    on_save = function(state, page) end,
    on_close = function(state, page) end,

    -- Data persistence (rarely overridden)
    save = function(state, page) end,
    load = function(state, page) end,
}

--- @param handler_path? string
--- @return radar.PageHandler
function M.create(handler_path)
    local handler = {
        handler_path = handler_path,
    }

    return setmetatable(handler, {
        __index = default_methods
    })
end


return M
