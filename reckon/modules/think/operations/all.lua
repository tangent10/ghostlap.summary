--- All operation: Check if all items match predicate
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.all'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Check if all items match predicate
--- Requires List<T> shape
--- @param mind Mind
--- @param predicate function Function(item, mind) -> boolean
--- @return Mind Mind with attention=boolean, shape=Boolean
function M.all(mind, predicate)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "All requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention

    for _, item in ipairs(items) do
        if not predicate(item, mind) then
            local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
            return Mind.of(false, Shape.parse("Boolean"))
                :_copy_context(mind)
        end
    end

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    return Mind.of(true, Shape.parse("Boolean"))
        :_copy_context(mind)
end

return M
