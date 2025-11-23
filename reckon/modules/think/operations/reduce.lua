--- Reduce operation: Fold/reduce list to single value
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.reduce'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Reduce list to single value using accumulator function
--- Requires List<T> shape
--- @param mind Mind
--- @param fn function Function(accumulator, item, mind) -> new_accumulator
--- @param initial any Initial accumulator value
--- @return Mind Mind with attention=reduced value, shape inferred from result
function M.reduce(mind, fn, initial)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "Reduce requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention
    local accumulator = initial

    for _, item in ipairs(items) do
        accumulator = fn(accumulator, item, mind)
    end

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    local new_shape = Shape.infer(accumulator)
    return Mind.of(accumulator, new_shape)
        :_copy_context(mind)
end

return M
