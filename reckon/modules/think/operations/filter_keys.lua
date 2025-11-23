--- FilterKeys Operation: Filter props by key patterns
--- Filters the props of each notion based on key matching predicates
--- Uses the same predicate system as Query but operates on prop keys instead of values
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.filter_keys'

local M = {}

--- Check if a value matches a predicate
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
local evaluate_conditions

--- Evaluate boolean operators (AND/OR/NOT)
--- @param conditions table Conditions with AND/OR/NOT keys
--- @param key string The prop key to test
--- @return boolean
local function evaluate_boolean_conditions(conditions, key)
    -- Handle OR
    if conditions.OR then
        for _, subcond in ipairs(conditions.OR) do
            if evaluate_conditions(subcond, key) then
                return true
            end
        end
        return false
    end

    -- Handle AND (explicit)
    if conditions.AND then
        for _, subcond in ipairs(conditions.AND) do
            if not evaluate_conditions(subcond, key) then
                return false
            end
        end
        return true
    end

    -- Handle NOT
    if conditions.NOT then
        return not evaluate_conditions(conditions.NOT, key)
    end

    -- Shouldn't reach here
    return true
end

--- Evaluate conditions against a prop key
--- @param conditions table|string|function Conditions to evaluate
--- @param key string The prop key to test
--- @return boolean
evaluate_conditions = function(conditions, key)
    if not conditions then
        return true
    end

    -- Check for boolean operators
    if type(conditions) == "table" and (conditions.AND or conditions.OR or conditions.NOT) then
        return evaluate_boolean_conditions(conditions, key)
    end

    -- Simple condition (could be string, function, or table with operators)
    return key_matches_predicate(key, conditions)
end

--- FilterKeys operation for Mind
--- Filters the props of each notion based on key matching predicates
--- Requires List<Notion> shape
--- @param conditions table|string|function Key matching conditions
--- @return Mind Mind with notions containing only matching props
function M.filter_keys(self, conditions)
    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

    -- Validate shape
    if not self.shape:matches("List<Notion>") then
        return Mind.error("FilterKeys requires List<Notion> shape, got: " .. tostring(self.shape))
    end

    local notions = self.attention
    local filtered_notions = {}

    -- Filter props for each notion
    for _, notion in ipairs(notions) do
        local filtered_props = {}

        -- Test each prop against conditions
        for _, prop in ipairs(notion.props) do
            if evaluate_conditions(conditions, prop.key) then
                table.insert(filtered_props, prop)
            end
        end

        -- Create a new notion with filtered props
        local Props = require('ghostlap.radar.layouts.reckon.modules.notions.props')
        local Notion = require('ghostlap.radar.layouts.reckon.modules.notions.notion')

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

    -- Count total matching props
    local total_props = 0
    for _, notion in ipairs(filtered_notions) do
        total_props = total_props + #notion.props
    end

    return Mind.of(filtered_notions, Shape.parse("List<Notion>"))
        :Tell(string.format("FilterKeys matched %d total props across %d notions",
            total_props, #filtered_notions))
end

return M
