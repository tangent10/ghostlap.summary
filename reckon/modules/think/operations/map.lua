--- Map Operation: Transform each item in a list
--- Works on List<T> shapes
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.map'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Map operation for Mind
--- Transforms each item in attention using the provided function
--- Only works on List<T> shapes
--- @param fn function Function(item, mind) -> transformed_item
--- @return Mind Mind with transformed items (shape inferred from first result)
function M.map(self, fn)
    -- Check shape
    if not self.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format("Map requires List<T> shape, got: %s", tostring(self.shape)))
    end

    return self:Bind(function(items)
        local mapped = {}
        for _, item in ipairs(items) do
            local transformed = fn(item, self)
            table.insert(mapped, transformed)
        end

        -- Infer new shape from first transformed item
        local new_shape
        if #mapped > 0 then
            local item_shape = Shape.infer(mapped[1])
            new_shape = Shape.parse("List<" .. item_shape.str .. ">")
        else
            -- Empty list - preserve generic List shape
            new_shape = Shape.parse("List<Any>")
        end

        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.of(mapped, new_shape)
    end)
end

return M
