--- Distinct operation: Remove duplicates from List
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.distinct'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Remove duplicates from List
--- Requires List<T> shape
--- @param mind Mind
--- @param key_fn? function Optional key selector function(item, mind) -> key for deduplication
--- @return Mind Mind with distinct items (preserves first occurrence)
function M.distinct(mind, key_fn)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "Distinct requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention
    local seen = {}
    local result = {}

    for _, item in ipairs(items) do
        local key
        if key_fn then
            key = key_fn(item, mind)
        else
            -- Use item itself as key (works for primitives)
            key = item
        end

        -- Handle table keys by serializing
        if type(key) == "table" then
            key = vim.inspect(key)
        end

        if not seen[key] then
            seen[key] = true
            table.insert(result, item)
        end
    end

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    return Mind.of(result, mind.shape)
        :_copy_context(mind)
end

return M
