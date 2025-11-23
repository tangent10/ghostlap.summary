--- Filter Operation: Filter items based on predicate
--- Works on List<T> shapes
--- Supports special KEYS operator for filtering Notion props by key patterns
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.filter'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Check if a key matches a predicate
--- @param key string The prop key to test
--- @param predicate_value any Predicate value (string, table with operators, or function)
--- @return boolean
local function key_matches_predicate(key, predicate_value)
    -- Case 1: Primitive value → exact match
    if type(predicate_value) ~= "table" and type(predicate_value) ~= "function" then
        return key == tostring(predicate_value)
    end

    -- Case 2: Function → direct Lua predicate
    if type(predicate_value) == "function" then
        return predicate_value(key)
    end

    -- Case 3: Table with operators
    for operator, value in pairs(predicate_value) do
        local match = false

        if operator == "exact" then
            match = key == tostring(value)
        elseif operator == "contains" then
            match = key:find(tostring(value), 1, true) ~= nil
        elseif operator == "not_contains" then
            match = key:find(tostring(value), 1, true) == nil
        elseif operator == "starts_with" then
            match = key:sub(1, #tostring(value)) == tostring(value)
        elseif operator == "ends_with" then
            local val_str = tostring(value)
            match = key:sub(-#val_str) == val_str
        elseif operator == "pattern" then
            -- Lua pattern matching
            match = key:match(tostring(value)) ~= nil
        elseif operator == "in_array" then
            if type(value) ~= "table" then
                error("in_array operator requires a table of values")
            end
            for _, v in ipairs(value) do
                if key == tostring(v) then
                    match = true
                    break
                end
            end
        elseif operator == "not_in" then
            if type(value) ~= "table" then
                error("not_in operator requires a table of values")
            end
            match = true
            for _, v in ipairs(value) do
                if key == tostring(v) then
                    match = false
                    break
                end
            end
        else
            error(string.format("Unknown operator: %s", operator))
        end

        -- All operators in a table must match (implicit AND)
        if not match then
            return false
        end
    end

    return true
end

-- Forward declaration
local evaluate_key_conditions

--- Evaluate boolean operators (AND/OR/NOT) for key matching
--- @param conditions table Conditions with AND/OR/NOT keys
--- @param key string The prop key to test
--- @return boolean
local function evaluate_key_boolean_conditions(conditions, key)
    -- Handle OR
    if conditions.OR then
        for _, subcond in ipairs(conditions.OR) do
            if evaluate_key_conditions(subcond, key) then
                return true
            end
        end
        return false
    end

    -- Handle AND (explicit)
    if conditions.AND then
        for _, subcond in ipairs(conditions.AND) do
            if not evaluate_key_conditions(subcond, key) then
                return false
            end
        end
        return true
    end

    -- Handle NOT
    if conditions.NOT then
        return not evaluate_key_conditions(conditions.NOT, key)
    end

    -- Shouldn't reach here
    return true
end

--- Evaluate conditions against a prop key
--- @param conditions table|string|function Conditions to evaluate
--- @param key string The prop key to test
--- @return boolean
evaluate_key_conditions = function(conditions, key)
    if not conditions then
        return true
    end

    -- Check for boolean operators
    if type(conditions) == "table" and (conditions.AND or conditions.OR or conditions.NOT) then
        return evaluate_key_boolean_conditions(conditions, key)
    end

    -- Simple condition (could be string, function, or table with operators)
    return key_matches_predicate(key, conditions)
end

--- Build composite predicate from AND/OR/NOT table
--- @param predicate_spec table|function Predicate or {AND/OR/NOT = ...}
--- @return function Composed predicate function
local function build_predicate(predicate_spec)
    -- Simple function predicate
    if type(predicate_spec) == "function" then
        return predicate_spec
    end

    -- Boolean logic
    if type(predicate_spec) == "table" then
        -- OR
        if predicate_spec.OR then
            local predicates = {}
            for _, pred in ipairs(predicate_spec.OR) do
                table.insert(predicates, build_predicate(pred))
            end
            return function(item, mind)
                for _, pred in ipairs(predicates) do
                    if pred(item, mind) then
                        return true
                    end
                end
                return false
            end
        end

        -- AND
        if predicate_spec.AND then
            local predicates = {}
            for _, pred in ipairs(predicate_spec.AND) do
                table.insert(predicates, build_predicate(pred))
            end
            return function(item, mind)
                for _, pred in ipairs(predicates) do
                    if not pred(item, mind) then
                        return false
                    end
                end
                return true
            end
        end

        -- NOT
        if predicate_spec.NOT then
            local pred = build_predicate(predicate_spec.NOT)
            return function(item, mind)
                return not pred(item, mind)
            end
        end
    end

    error("Invalid predicate specification: " .. type(predicate_spec))
end

--- Filter operation for Mind
--- Filters items in attention based on predicate function or boolean logic
--- Only works on List<T> shapes
--- Supports special KEYS operator for List<Notion> to filter props by key patterns
--- @param predicate function|table Function(item, mind) -> boolean or {AND/OR/NOT = ...} or {KEYS = ...}
--- @return Mind Mind with filtered items
function M.filter(self, predicate)
    -- Check shape
    if not self.shape:matches("List<*>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format("Filter requires List<T> shape, got: %s", tostring(self.shape)))
    end

    -- Check for KEYS operator (special case for List<Notion>)
    if type(predicate) == "table" and predicate.KEYS then
        if not self.shape:matches("List<Notion>") then
            local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
            return Mind.error("KEYS operator requires List<Notion> shape")
        end

        local keys_condition = predicate.KEYS
        return self:Bind(function(notions)
            local filtered_notions = {}
            local Props = require('ghostlap.radar.layouts.reckon.modules.notions.props')
            local Notion = require('ghostlap.radar.layouts.reckon.modules.notions.notion')

            -- Filter props for each notion
            for _, notion in ipairs(notions) do
                local filtered_props = {}

                -- Test each prop against conditions
                for _, prop in ipairs(notion.props) do
                    if evaluate_key_conditions(keys_condition, prop.key) then
                        table.insert(filtered_props, prop)
                    end
                end

                -- Create a new notion with filtered props
                local filtered_notion = Notion.new({
                    notion_id = notion.notion_id,
                    name = notion.name,
                    timestamp = notion.timestamp,
                    lines = notion.lines,
                    props = Props.new(filtered_props),
                    metadata_style = notion.metadata_style
                })

                table.insert(filtered_notions, filtered_notion)
            end

            local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
            return Mind.of(filtered_notions, self.shape)
        end)
    end

    -- Standard predicate filtering
    -- Build composite predicate if needed
    local pred_fn = build_predicate(predicate)

    return self:Bind(function(items)
        local filtered = {}
        for _, item in ipairs(items) do
            if pred_fn(item, self) then
                table.insert(filtered, item)
            end
        end

        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.of(filtered, self.shape)  -- Preserve shape
    end)
end

return M
