--- ToArray operation: Extract List items as plain array
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.to_array'

local M = {}

--- Extract items from List as plain Lua array
--- Requires List<T> shape
--- Returns plain array (not wrapped in Mind) - this is a terminal operation
--- Note: Usually you'd just use :Attention() instead, but this provides
--- explicit semantics and shape checking
--- @param mind Mind
--- @return table Array of items
function M.to_array(mind)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        error(string.format(
            "ToArray requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    return mind.attention
end

return M
