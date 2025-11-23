--- FlatMap operation: Map then flatten
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.flat_map'

local M = {}

--- Map over items and flatten the result
--- Combines Map + Flatten
--- @param mind Mind
--- @param fn function Function(item, mind) -> array
--- @return Mind Mind with flattened mapped results
function M.flat_map(mind, fn)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "FlatMap requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    -- Use Map then Flatten
    return mind:Map(fn):Flatten()
end

return M
