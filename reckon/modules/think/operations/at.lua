--- At operation: Get item at specific index from List
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.at'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Get item at index from a List (1-based indexing)
--- Requires List<T> shape
--- Returns Nothing if index out of bounds
--- @param mind Mind
--- @param index number 1-based index
--- @return Mind Mind with attention=item, shape inferred (or Nothing if out of bounds)
function M.at(mind, index)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "At requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention
    local item = items[index]

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')

    -- Return nothing if out of bounds
    if item == nil then
        return Mind.nothing()
            :_copy_context(mind)
    end

    -- Infer shape from item
    local new_shape = Shape.infer(item)
    return Mind.of(item, new_shape)
        :_copy_context(mind)
end

return M
