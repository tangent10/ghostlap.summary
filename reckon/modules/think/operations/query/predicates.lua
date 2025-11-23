--- Predicates module: Maps predicate operators to SQL clauses
--- Handles conversion of query predicates to SQL WHERE conditions

--- @class PredicateOperators
--- @field exact? string|number Exact match
--- @field contains? string Pattern contains substring
--- @field not_contains? string Pattern does not contain substring
--- @field starts_with? string Pattern starts with prefix
--- @field ends_with? string Pattern ends with suffix
--- @field gt? string|number Greater than
--- @field gte? string|number Greater than or equal
--- @field lt? string|number Less than
--- @field lte? string|number Less than or equal
--- @field in_array? (string|number)[] Value in array
--- @field not_in? (string|number)[] Value not in array

--- @alias PredicateValue string|number|PredicateOperators|function

local M = {}

--- Known notion table fields (everything else is assumed to be a prop)
M.notion_fields = {
    notion_id = true,
    name = true,
    content = true,
    created_at = true,
    updated_at = true,
    metadata_style = true,
}

--- Check if a key is a notion table field (vs a prop key)
--- @param key string
--- @return boolean
function M.is_notion_field(key)
    return M.notion_fields[key] ~= nil
end

--- SQL-mappable operators for value comparisons
--- Each returns a SQL fragment for the value comparison
--- @param field_name string The SQL field name (e.g., "value" for props, "n.content" for fields)
--- @param value any The value to compare against
--- @param escape_fn function The appropriate escape function
--- @return string SQL clause fragment
M.operators = {
    exact = function(field_name, value, escape_fn)
        return string.format("%s = '%s'", field_name, escape_fn(tostring(value)))
    end,

    contains = function(field_name, value, escape_fn)
        return string.format("%s LIKE '%%%s%%'", field_name, escape_fn(tostring(value)))
    end,

    not_contains = function(field_name, value, escape_fn)
        return string.format("%s NOT LIKE '%%%s%%'", field_name, escape_fn(tostring(value)))
    end,

    starts_with = function(field_name, value, escape_fn)
        return string.format("%s LIKE '%s%%'", field_name, escape_fn(tostring(value)))
    end,

    ends_with = function(field_name, value, escape_fn)
        return string.format("%s LIKE '%%%s'", field_name, escape_fn(tostring(value)))
    end,

    gt = function(field_name, value, escape_fn)
        return string.format("%s > '%s'", field_name, escape_fn(tostring(value)))
    end,

    gte = function(field_name, value, escape_fn)
        return string.format("%s >= '%s'", field_name, escape_fn(tostring(value)))
    end,

    lt = function(field_name, value, escape_fn)
        return string.format("%s < '%s'", field_name, escape_fn(tostring(value)))
    end,

    lte = function(field_name, value, escape_fn)
        return string.format("%s <= '%s'", field_name, escape_fn(tostring(value)))
    end,

    in_array = function(field_name, values, escape_fn)
        if type(values) ~= "table" then
            error("in_array operator requires a table of values")
        end
        local escaped_values = {}
        for _, v in ipairs(values) do
            table.insert(escaped_values, string.format("'%s'", escape_fn(tostring(v))))
        end
        return string.format("%s IN (%s)", field_name, table.concat(escaped_values, ", "))
    end,

    not_in = function(field_name, values, escape_fn)
        if type(values) ~= "table" then
            error("not_in operator requires a table of values")
        end
        local escaped_values = {}
        for _, v in ipairs(values) do
            table.insert(escaped_values, string.format("'%s'", escape_fn(tostring(v))))
        end
        return string.format("%s NOT IN (%s)", field_name, table.concat(escaped_values, ", "))
    end,
}

--- Check if a value is a Lua function (for Lua-only filtering)
--- @param value any
--- @return boolean
function M.is_lua_function(value)
    return type(value) == "function"
end

--- Check if an operator can be mapped to SQL
--- @param operator string
--- @return boolean
function M.is_sql_mappable(operator)
    return M.operators[operator] ~= nil
end

--- Build WHERE clause for a notion field condition
--- @param field_name string The notion field name (e.g., "content", "name")
--- @param operator string The operator name
--- @param value any The value to compare
--- @param escape_sql function SQL escaping function
--- @param escape_sql_like function SQL LIKE escaping function
--- @return string SQL WHERE clause fragment
function M.build_field_clause(field_name, operator, value, escape_sql, escape_sql_like)
    local operator_fn = M.operators[operator]
    if not operator_fn then
        error(string.format("Unknown operator: %s", operator))
    end

    local escape_fn = (operator == "contains" or operator == "not_contains" or
                       operator == "starts_with" or operator == "ends_with")
        and escape_sql_like or escape_sql

    local full_field_name = "n." .. field_name
    return operator_fn(full_field_name, value, escape_fn)
end

--- Build EXISTS subquery for a prop condition
--- @param key string The prop key to match
--- @param operator string The operator name
--- @param value any The value to compare
--- @param escape_sql function SQL escaping function
--- @param escape_sql_like function SQL LIKE escaping function
--- @return string SQL EXISTS clause
function M.build_prop_exists(key, operator, value, escape_sql, escape_sql_like)
    local operator_fn = M.operators[operator]
    if not operator_fn then
        error(string.format("Unknown operator: %s", operator))
    end

    local escape_fn = (operator == "contains" or operator == "not_contains" or
                       operator == "starts_with" or operator == "ends_with")
        and escape_sql_like or escape_sql

    local value_clause = operator_fn("value", value, escape_fn)

    return string.format(
        [[EXISTS (SELECT 1 FROM props WHERE props.notion_id = n.notion_id AND key = '%s' AND %s)]],
        escape_sql(key),
        value_clause
    )
end

--- Build EXISTS subquery for key existence check
--- @param key string The prop key to check for
--- @param escape_sql function SQL escaping function
--- @return string SQL EXISTS clause
function M.build_prop_key_exists(key, escape_sql)
    return string.format(
        [[EXISTS (SELECT 1 FROM props WHERE props.notion_id = n.notion_id AND key = '%s')]],
        escape_sql(key)
    )
end

--- Build EXISTS subquery for key pattern matching
--- @param operator string The operator name (exact, contains, starts_with, etc.)
--- @param value any The value to match against key
--- @param escape_sql function SQL escaping function
--- @param escape_sql_like function SQL LIKE escaping function
--- @return string SQL EXISTS clause
function M.build_prop_key_pattern(operator, value, escape_sql, escape_sql_like)
    local escape_fn = (operator == "contains" or operator == "not_contains" or
                       operator == "starts_with" or operator == "ends_with")
        and escape_sql_like or escape_sql

    local key_clause
    if operator == "exact" then
        key_clause = string.format("key = '%s'", escape_fn(tostring(value)))
    elseif operator == "contains" then
        key_clause = string.format("key LIKE '%%%s%%'", escape_fn(tostring(value)))
    elseif operator == "not_contains" then
        key_clause = string.format("key NOT LIKE '%%%s%%'", escape_fn(tostring(value)))
    elseif operator == "starts_with" then
        key_clause = string.format("key LIKE '%s%%'", escape_fn(tostring(value)))
    elseif operator == "ends_with" then
        key_clause = string.format("key LIKE '%%%s'", escape_fn(tostring(value)))
    elseif operator == "in_array" then
        if type(value) ~= "table" then
            error("in_array operator requires a table of values")
        end
        local escaped_values = {}
        for _, v in ipairs(value) do
            table.insert(escaped_values, string.format("'%s'", escape_sql(tostring(v))))
        end
        key_clause = string.format("key IN (%s)", table.concat(escaped_values, ", "))
    elseif operator == "not_in" then
        if type(value) ~= "table" then
            error("not_in operator requires a table of values")
        end
        local escaped_values = {}
        for _, v in ipairs(value) do
            table.insert(escaped_values, string.format("'%s'", escape_sql(tostring(v))))
        end
        key_clause = string.format("key NOT IN (%s)", table.concat(escaped_values, ", "))
    else
        error(string.format("Unsupported key pattern operator: %s", operator))
    end

    return string.format(
        [[EXISTS (SELECT 1 FROM props WHERE props.notion_id = n.notion_id AND %s)]],
        key_clause
    )
end

--- Parse a predicate value into operator and value
--- Handles three cases:
--- 1. Primitive value → {operator="exact", value=primitive}
--- 2. Table with operators → {operator1=val1, operator2=val2, ...}
--- 3. Function → {lua_function=fn}
--- @param predicate_value any
--- @return table[] Array of {operator: string, value: any} or {lua_function: function}
function M.parse_predicate(predicate_value)
    -- Case 1: Primitive value (string, number, boolean) → exact match
    if type(predicate_value) ~= "table" and type(predicate_value) ~= "function" then
        return {{operator = "exact", value = predicate_value}}
    end

    -- Case 2: Function → Lua-only filtering
    if type(predicate_value) == "function" then
        return {{lua_function = predicate_value}}
    end

    -- Case 3: Table with operators
    local parsed = {}
    for operator, value in pairs(predicate_value) do
        if M.is_sql_mappable(operator) then
            table.insert(parsed, {operator = operator, value = value})
        else
            error(string.format("Unknown operator: %s", operator))
        end
    end

    if #parsed == 0 then
        error("Predicate table contains no valid operators")
    end

    return parsed
end

return M
