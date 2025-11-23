--- Skip Operation: Skip first N items
--- Works on List<T> shapes
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.skip'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Skip operation for Mind
--- Skips first N items from list
--- @param n number Number of items to skip
--- @return Mind Mind with remaining items
function M.skip(self, n)
    -- Check shape
    if not self.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format("Skip requires List<T> shape, got: %s", tostring(self.shape)))
    end

    return self:Bind(function(items)
        local remaining = {}
        for i = n + 1, #items do
            table.insert(remaining, items[i])
        end

        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.of(remaining, self.shape)  -- Preserve shape
    end)
end

return M
