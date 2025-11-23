--- Sort Operation: Sort items by comparator
--- Works on List<T> shapes
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.sort'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Sort operation for Mind
--- Sorts items using comparator function
--- @param comparator function Function that takes (a, b, mind) and returns boolean (a < b)
--- @return Mind Mind with sorted items
function M.sort(self, comparator)
    -- Check shape
    if not self.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format("Sort requires List<T> shape, got: %s", tostring(self.shape)))
    end

    return self:Bind(function(items)
        local sorted = vim.deepcopy(items)
        table.sort(sorted, function(a, b)
            return comparator(a, b, self)
        end)

        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.of(sorted, self.shape)  -- Preserve shape
    end)
end

return M
