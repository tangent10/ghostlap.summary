--- Find operation: Find first item matching predicate
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.find'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Find first item matching predicate
--- Requires List<T> shape
--- Returns Nothing if no match found
--- @param mind Mind
--- @param predicate function Function(item, mind) -> boolean
--- @return Mind Mind with attention=found item, shape=T or Nothing
function M.find(mind, predicate)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "Find requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention

    for _, item in ipairs(items) do
        if predicate(item, mind) then
            -- Found match - infer shape from item
            local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
            local new_shape = Shape.infer(item)
            return Mind.of(item, new_shape)
                :_copy_context(mind)
        end
    end

    -- No match found
    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    return Mind.nothing()
        :_copy_context(mind)
end

return M
