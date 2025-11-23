--- Flatten operation: Flatten nested lists
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.flatten'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Flatten one level of nesting
--- Requires List<List<T>> shape
--- @param mind Mind
--- @return Mind Mind with attention=flattened list, shape=List<T>
function M.flatten(mind)
    -- Check shape (should be List<List<*>>)
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "Flatten requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention
    local flattened = {}

    for _, item in ipairs(items) do
        if type(item) == "table" and #item > 0 then
            -- Item is an array, flatten it
            for _, inner in ipairs(item) do
                table.insert(flattened, inner)
            end
        else
            -- Item is not an array, add as-is
            table.insert(flattened, item)
        end
    end

    -- Try to infer inner type from shape
    local new_shape
    if mind.shape:matches("List<List<*>>") then
        -- Extract inner type: List<List<Notion>> -> List<Notion>
        if #mind.shape.params > 0 and #mind.shape.params[1].params > 0 then
            new_shape = Shape.parse("List<" .. mind.shape.params[1].params[1]:to_string() .. ">")
        else
            new_shape = Shape.parse("List<Any>")
        end
    else
        -- Infer from result
        new_shape = Shape.infer(flattened)
    end

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    return Mind.of(flattened, new_shape)
        :_copy_context(mind)
end

return M
