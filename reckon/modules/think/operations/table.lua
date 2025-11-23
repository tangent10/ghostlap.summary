--- Table operation: Format items as aligned plaintext table
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.table'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Collect all unique keys from all items
--- @param items table[] Array of tables
--- @return string[] Sorted array of unique keys
local function collect_all_keys(items)
    local key_set = {}
    for _, item in ipairs(items) do
        for key, _ in pairs(item) do
            key_set[key] = true
        end
    end
    local keys = {}
    for key, _ in pairs(key_set) do
        table.insert(keys, key)
    end
    table.sort(keys)
    return keys
end

--- Format items as aligned plaintext table
--- Requires List<T> where items are tables with string/number values
--- @param mind Mind
--- @param opts? table|string[] Options table or array of column names
---   - cols?: string[]|"all_keys"|function Column specification:
---       - string[]: explicit column names
---       - "all_keys": scan all items for unique keys
---       - function(key): predicate to filter keys from all items
---       - nil: use keys from first item (default)
--- @return Mind Mind with attention=string[], shape=List<String>
function M.table(mind, opts)
    -- Check shape
    if not mind.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "Table requires List<T>, got: %s",
            mind.shape.str
        ))
    end

    local items = mind.attention

    if #items == 0 then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.of({"(empty)"}, Shape.parse("List<String>"))
            :_copy_context(mind)
    end

    -- Normalize opts (allow array shorthand for cols)
    if type(opts) == "table" and #opts > 0 then
        -- Array shorthand: Table({"col1", "col2"})
        opts = {cols = opts}
    elseif opts == nil then
        opts = {}
    end

    -- Get column names based on opts.cols
    local columns = {}
    local cols_spec = opts.cols

    if cols_spec == "all_keys" then
        -- Scan all items for unique keys
        columns = collect_all_keys(items)
    elseif type(cols_spec) == "function" then
        -- Collect all keys, then filter with predicate
        local all_keys = collect_all_keys(items)
        for _, key in ipairs(all_keys) do
            if cols_spec(key) then
                table.insert(columns, key)
            end
        end
    elseif type(cols_spec) == "table" then
        -- Explicit column list
        columns = cols_spec
    else
        -- Default: keys from first item, sorted
        local first = items[1]
        for key, _ in pairs(first) do
            table.insert(columns, key)
        end
        table.sort(columns)
    end

    -- Calculate column widths
    local widths = {}
    for _, col in ipairs(columns) do
        widths[col] = #col  -- Start with column name length
    end

    -- Check all rows for max width
    for _, item in ipairs(items) do
        for _, col in ipairs(columns) do
            local value = item[col]
            local str = value ~= nil and tostring(value) or ""
            widths[col] = math.max(widths[col], #str)
        end
    end

    -- Build header
    local header_parts = {}
    local separator_parts = {}
    for _, col in ipairs(columns) do
        local width = widths[col]
        table.insert(header_parts, col .. string.rep(" ", width - #col))
        table.insert(separator_parts, string.rep("-", width))
    end

    local lines = {}
    table.insert(lines, table.concat(header_parts, "  "))
    table.insert(lines, table.concat(separator_parts, "  "))

    -- Build rows
    for _, item in ipairs(items) do
        local row_parts = {}
        for _, col in ipairs(columns) do
            local value = item[col]
            local str = value ~= nil and tostring(value) or ""
            local width = widths[col]
            table.insert(row_parts, str .. string.rep(" ", width - #str))
        end
        table.insert(lines, table.concat(row_parts, "  "))
    end

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    return Mind.of(lines, Shape.parse("List<String>"))
        :_copy_context(mind)
end

return M
