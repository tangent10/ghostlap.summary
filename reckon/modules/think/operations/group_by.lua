--- GroupBy Operation: Group items by key
--- Works on List<T> shapes
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.group_by'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- GroupBy operation for Mind
--- Groups items by key selector function
--- Returns Mind with List<Group> where Group = {key, items}
--- @param key_selector function Function that takes (item, mind) and returns grouping key
--- @return Mind Mind with grouped items
function M.group_by(self, key_selector)
    -- Check shape
    if not self.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format("GroupBy requires List<T> shape, got: %s", tostring(self.shape)))
    end

    return self:Bind(function(items)
        local groups = {}  -- Map from key to items array
        local keys_order = {}  -- Track insertion order of keys

        -- Group items by key
        for _, item in ipairs(items) do
            local key = key_selector(item, self)
            if groups[key] == nil then
                groups[key] = {}
                table.insert(keys_order, key)
            end
            table.insert(groups[key], item)
        end

        -- Build result array with {key, items} objects
        local result = {}
        for _, key in ipairs(keys_order) do
            table.insert(result, {
                key = key,
                items = groups[key]
            })
        end

        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        -- Shape becomes List<Group> (simplified for now)
        return Mind.of(result, Shape.parse("List<Group>"))
    end)
end

return M
