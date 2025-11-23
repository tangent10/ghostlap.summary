--- Count operation: Get number of items in List
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.count'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Count items in a List
--- Requires List<T> shape
--- @param mind Mind
--- @return Mind Mind with attention=count, shape=Number
function M.count(mind)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "Count requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention
    local count = #items

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    return Mind.of(count, Shape.parse("Number"))
        :_copy_context(mind)
end

return M
