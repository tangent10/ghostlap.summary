--- First operation: Get first item from List
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.first'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Get first item from a List
--- Requires List<T> shape
--- Returns Nothing if list is empty
--- @param mind Mind
--- @return Mind Mind with attention=first_item, shape inferred (or Nothing if empty)
function M.first(mind)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "First requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention
    local first_item = items[1]

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')

    -- Return nothing if empty
    if first_item == nil then
        return Mind.nothing()
            :_copy_context(mind)
    end

    -- Infer shape from first item
    local new_shape = Shape.infer(first_item)
    return Mind.of(first_item, new_shape)
        :_copy_context(mind)
end

return M
