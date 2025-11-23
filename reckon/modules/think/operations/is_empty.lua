--- IsEmpty operation: Check if List is empty
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.is_empty'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Check if List is empty
--- Requires List<T> shape
--- @param mind Mind
--- @return Mind Mind with attention=boolean, shape=Boolean
function M.is_empty(mind)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "IsEmpty requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention
    local is_empty = #items == 0

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    return Mind.of(is_empty, Shape.parse("Boolean"))
        :_copy_context(mind)
end

return M
