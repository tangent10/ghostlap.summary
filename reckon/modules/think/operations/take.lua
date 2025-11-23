--- Take Operation: Take first N items
--- Works on List<T> shapes
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.take'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Take operation for Mind
--- Takes first N items from list
--- @param n number Number of items to take
--- @return Mind Mind with first N items
function M.take(self, n)
    -- Check shape
    if not self.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format("Take requires List<T> shape, got: %s", tostring(self.shape)))
    end

    return self:Bind(function(items)
        local taken = {}
        for i = 1, math.min(n, #items) do
            table.insert(taken, items[i])
        end

        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.of(taken, self.shape)  -- Preserve shape
    end)
end

return M
