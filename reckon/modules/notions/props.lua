--- ReckonProps: Metatable-enhanced props array for efficient key-based access

--- @alias radar.PropValue string|number|boolean|(string|number|boolean)[]

--- @class radar.ReckonProp
--- @field key string Property key
--- @field value radar.PropValue
--- @field sequence integer Order of appearance (1-indexed)

--- @class radar.ReckonProps : radar.ReckonProp[]
--- @field [string] radar.PropValue? direct dot-access to mimic dict-like behavior
local M = {}

local ReckonProps = {}

--- Metatable __index for dot-notation access to props
--- Searches the props array for matching key(s) and returns:
---   - nil if no matches
---   - single value if one match
---   - array of values if multiple matches (repeated keys)
ReckonProps.__index = function(tbl, key)
    local matches = {}

    for _, prop in ipairs(tbl) do
        if prop.key == key then
            table.insert(matches, prop.value)
        end
    end

    if #matches == 0 then
        return nil
    elseif #matches == 1 then
        return matches[1]
    else
        return matches
    end
end

--- Metatable __newindex for setting prop values
--- Sets or updates prop values in the array:
---   - If value is nil, removes all props with that key
---   - If key exists, updates the first matching prop's value
---   - If key doesn't exist, adds a new prop to the array
ReckonProps.__newindex = function(tbl, key, value)
    if value == nil then
        -- Remove all props with this key
        for i = #tbl, 1, -1 do
            if tbl[i].key == key then
                table.remove(tbl, i)
            end
        end
    else
        -- Find existing prop and update it
        local found = false
        for _, prop in ipairs(tbl) do
            if prop.key == key then
                prop.value = value
                found = true
                break
            end
        end

        -- If not found, add new prop
        if not found then
            table.insert(tbl, {
                key = key,
                value = value,
                sequence = #tbl + 1
            })
        end
    end
end

--- Create a new ReckonProps object from a props array
--- @param props_array radar.ReckonProp[]? Optional array of props
--- @return radar.ReckonProp[] Props array with ReckonProps metatable attached
function M.new(props_array)
    props_array = props_array or {}
    return setmetatable(props_array, ReckonProps)
end

return M
