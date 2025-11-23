--- Iter operation: Create iterator for List items
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.iter'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Create iterator function for items in List
--- Requires List<T> shape
--- Returns iterator function for use in for loops
--- Note: This extracts attention directly (not wrapped in Mind)
--- @param mind Mind
--- @return function Iterator function
function M.iter(mind)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        error(string.format(
            "Iter requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention
    local i = 0
    return function()
        i = i + 1
        if i <= #items then
            return items[i]
        end
    end
end

return M
