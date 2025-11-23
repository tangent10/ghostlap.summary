--- Shape Module: Type parsing, matching, and inference for Mind pipeline
--- Supports generic types like List<T>, Dict<K,V> and future constraint syntax
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.shape'

local M = {}

--- @class Shape
--- @field base string Base type name (e.g., "List", "String", "Notion")
--- @field params Shape[] Type parameters (e.g., for List<Notion>, params = [{base="Notion"}])
--- @field constraints table Parsed constraints (future: validation predicates)
--- @field raw string Original shape string
--- @field str string Computed property: string representation of shape
--- @field to_string fun(self: Shape): string Convert shape to string
--- @field matches fun(self: Shape, pattern: string): boolean Match shape against pattern (supports wildcards)
--- @field equals fun(self: Shape, other: Shape): boolean Check if two shapes are equal
local Shape = {}
local ShapeMethods = {}

-- Custom __index to provide .str property
Shape.__index = function(t, k)
    if k == "str" then
        return t:to_string()
    end
    return ShapeMethods[k]
end

--- Parse a shape string into a Shape object
--- Examples:
---   "String" → {base="String", params={}}
---   "List<Notion>" → {base="List", params=[{base="Notion"}]}
---   "Dict<String, Any>" → {base="Dict", params=[{base="String"}, {base="Any"}]}
--- @param shape_str string Shape descriptor
--- @return Shape
function M.parse(shape_str)
    if type(shape_str) ~= "string" then
        error("Shape.parse expects string, got: " .. type(shape_str))
    end

    -- Handle simple types (no generics)
    if not shape_str:match("[<>]") then
        return setmetatable({
            base = shape_str,
            params = {},
            constraints = {},
            raw = shape_str
        }, Shape)
    end

    -- Parse generic type: Base<Param1, Param2, ...>
    local base, params_str = shape_str:match("^([%w_]+)%s*<%s*(.+)%s*>$")
    if not base then
        error("Invalid shape syntax: " .. shape_str)
    end

    -- Parse parameters (comma-separated, respecting nested <>)
    local params = {}
    local depth = 0
    local current_param = ""

    for i = 1, #params_str do
        local char = params_str:sub(i, i)

        if char == "<" then
            depth = depth + 1
            current_param = current_param .. char
        elseif char == ">" then
            depth = depth - 1
            current_param = current_param .. char
        elseif char == "," and depth == 0 then
            -- End of parameter
            local trimmed = current_param:match("^%s*(.-)%s*$")
            if trimmed ~= "" then
                table.insert(params, M.parse(trimmed))  -- Recursive parse
            end
            current_param = ""
        else
            current_param = current_param .. char
        end
    end

    -- Add final parameter
    local trimmed = current_param:match("^%s*(.-)%s*$")
    if trimmed ~= "" then
        table.insert(params, M.parse(trimmed))
    end

    return setmetatable({
        base = base,
        params = params,
        constraints = {},
        raw = shape_str
    }, Shape)
end

--- Create an empty shape
--- @return Shape
function M.empty()
    return M.parse("Empty")
end

--- Convert Shape back to string
--- @return string
function ShapeMethods:to_string()
    if #self.params == 0 then
        return self.base
    end

    local param_strs = {}
    for _, param in ipairs(self.params) do
        table.insert(param_strs, param:to_string())
    end

    return self.base .. "<" .. table.concat(param_strs, ", ") .. ">"
end

--- Allow tostring(shape) to work
Shape.__tostring = ShapeMethods.to_string

--- Match shape against a pattern (supports wildcards)
--- Examples:
---   List<Notion>:matches("List<*>") → true
---   List<Notion>:matches("List<Notion>") → true
---   List<Notion>:matches("Dict<*>") → false
---   String:matches("*") → true
--- @param pattern string Pattern to match against
--- @return boolean
function ShapeMethods:matches(pattern)
    -- Wildcard matches anything
    if pattern == "*" then
        return true
    end

    local pattern_shape = M.parse(pattern)

    -- Base types must match (unless pattern base is *)
    if pattern_shape.base ~= "*" and self.base ~= pattern_shape.base then
        return false
    end

    -- If pattern has no params, we're done
    if #pattern_shape.params == 0 then
        return true
    end

    -- Check parameter count
    if #self.params ~= #pattern_shape.params then
        return false
    end

    -- Recursively match parameters
    for i, param in ipairs(self.params) do
        if not param:matches(pattern_shape.params[i]:to_string()) then
            return false
        end
    end

    return true
end

--- Infer shape from a Lua value
--- Basic implementation - can be extended with context-aware inference later
--- @param value any Lua value to infer shape from
--- @return Shape
function M.infer(value)
    local value_type = type(value)

    if value_type == "nil" then
        return M.parse("Nothing")
    elseif value_type == "string" then
        return M.parse("String")
    elseif value_type == "number" then
        return M.parse("Number")
    elseif value_type == "boolean" then
        return M.parse("Boolean")
    elseif value_type == "function" then
        return M.parse("Function")
    elseif value_type == "table" then
        -- Check if it's an array (list)
        local is_array = #value > 0 or next(value) == nil
        if is_array then
            -- Try to infer element type from first element
            if #value > 0 then
                local elem_shape = M.infer(value[1])
                return M.parse("List<" .. elem_shape:to_string() .. ">")
            else
                return M.parse("List<Any>")
            end
        else
            -- It's a dictionary
            return M.parse("Dict<String, Any>")
        end
    else
        return M.parse("Any")
    end
end

--- Check if two shapes are equal
--- @param other Shape
--- @return boolean
function ShapeMethods:equals(other)
    if self.base ~= other.base then
        return false
    end

    if #self.params ~= #other.params then
        return false
    end

    for i, param in ipairs(self.params) do
        if not param:equals(other.params[i]) then
            return false
        end
    end

    return true
end

return M
