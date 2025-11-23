local Config = require("ghostlap.radar.config")
local State = require("ghostlap.radar.state")


--- @class ghostlap.Radar
--- @field Config radar.Config
--- @field state radar.State
local M = {
    Config = Config
}


--- bootstrap data dirs, load and initialize radar.State
--- sets up provided keymaps
--- @param config radar.Config
function M.setup(config)
    -- ensures the required dirs exist
    local cfg = Config.bootstrap(config)
    M.state = State.new(cfg)

    -- do this after initializing state so that layouts exist!
    M.setup_keymaps(config.remaps or {})
end


--- @param remaps radar.Remap[]
function M.setup_keymaps(remaps)
    for _, remap in ipairs(remaps) do
        local opts = remap.opts or {}
        vim.keymap.set(remap.mode, remap.lhs, remap.rhs, opts)
    end
end


-- define user commands
require("ghostlap.radar.commands")


return M
