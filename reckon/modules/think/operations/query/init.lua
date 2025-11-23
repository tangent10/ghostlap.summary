--- Query Operation: Database query operation for Mind
--- Fetches notions from database based on conditions
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.query'

local Predicates = require('ghostlap.radar.layouts.reckon.modules.think.operations.query.predicates')
local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')
local U = require('ghostlap.utils')

local M = {}

-- Forward declaration
local build_where_clause

--- Build boolean logic clause (AND/OR/NOT)
--- @param conditions table Conditions with AND/OR/NOT keys
--- @param escape_sql function SQL escaping function
--- @param escape_sql_like function SQL LIKE escaping function
--- @return string SQL clause
--- @return table[] Array of lua_filters
local function build_boolean_clause(conditions, escape_sql, escape_sql_like)
    local all_lua_filters = {}

    -- Handle OR
    if conditions.OR then
        local or_parts = {}
        for _, subcond in ipairs(conditions.OR) do
            local clause, lua_filters = build_where_clause(subcond, escape_sql, escape_sql_like)
            table.insert(or_parts, "(" .. clause .. ")")
            vim.list_extend(all_lua_filters, lua_filters)
        end
        return table.concat(or_parts, " OR "), all_lua_filters
    end

    -- Handle AND (explicit)
    if conditions.AND then
        local and_parts = {}
        for _, subcond in ipairs(conditions.AND) do
            local clause, lua_filters = build_where_clause(subcond, escape_sql, escape_sql_like)
            table.insert(and_parts, "(" .. clause .. ")")
            vim.list_extend(all_lua_filters, lua_filters)
        end
        return table.concat(and_parts, " AND "), all_lua_filters
    end

    -- Handle NOT
    if conditions.NOT then
        local clause, lua_filters = build_where_clause(conditions.NOT, escape_sql, escape_sql_like)
        vim.list_extend(all_lua_filters, lua_filters)
        return "NOT (" .. clause .. ")", all_lua_filters
    end

    -- Shouldn't reach here
    return "1=1", {}
end

--- Build SQL clause for KEYS conditions (key pattern matching)
--- @param keys_condition table|string Key pattern conditions
--- @param escape_sql function SQL escaping function
--- @param escape_sql_like function SQL LIKE escaping function
--- @return string SQL clause
local function build_keys_clause(keys_condition, escape_sql, escape_sql_like)
    -- Handle OR
    if type(keys_condition) == "table" and keys_condition.OR then
        local or_parts = {}
        for _, subcond in ipairs(keys_condition.OR) do
            table.insert(or_parts, "(" .. build_keys_clause(subcond, escape_sql, escape_sql_like) .. ")")
        end
        return table.concat(or_parts, " OR ")
    end

    -- Handle AND
    if type(keys_condition) == "table" and keys_condition.AND then
        local and_parts = {}
        for _, subcond in ipairs(keys_condition.AND) do
            table.insert(and_parts, "(" .. build_keys_clause(subcond, escape_sql, escape_sql_like) .. ")")
        end
        return table.concat(and_parts, " AND ")
    end

    -- Handle NOT
    if type(keys_condition) == "table" and keys_condition.NOT then
        return "NOT (" .. build_keys_clause(keys_condition.NOT, escape_sql, escape_sql_like) .. ")"
    end

    -- Simple key pattern: string or table with operators
    if type(keys_condition) == "string" then
        -- Exact match
        return Predicates.build_prop_key_pattern("exact", keys_condition, escape_sql, escape_sql_like)
    elseif type(keys_condition) == "table" then
        -- Table with operators
        local clauses = {}
        for operator, value in pairs(keys_condition) do
            local clause = Predicates.build_prop_key_pattern(operator, value, escape_sql, escape_sql_like)
            table.insert(clauses, clause)
        end
        return table.concat(clauses, " AND ")
    end

    error("Invalid KEYS condition type: " .. type(keys_condition))
end

--- Build SQL WHERE clause from conditions (supports AND/OR/NOT)
--- @param conditions table<string, any> Key-value predicates or {AND/OR/NOT = ...}
--- @param escape_sql function SQL escaping function
--- @param escape_sql_like function SQL LIKE escaping function
--- @return string SQL WHERE clause (without "WHERE" keyword)
--- @return table[] Array of lua_filters {key: string, fn: function}
build_where_clause = function(conditions, escape_sql, escape_sql_like)
    if not conditions or vim.tbl_isempty(conditions) then
        return "1=1", {}  -- No conditions, match all
    end

    -- Check for boolean operators (AND/OR/NOT)
    if conditions.AND or conditions.OR or conditions.NOT then
        return build_boolean_clause(conditions, escape_sql, escape_sql_like)
    end

    -- Simple conditions (implicit AND)
    local clause_parts = {}
    local lua_filters = {}

    for key, predicate_value in pairs(conditions) do
        -- Special handling for KEYS operator
        if key == "KEYS" then
            local keys_clause = build_keys_clause(predicate_value, escape_sql, escape_sql_like)
            table.insert(clause_parts, keys_clause)
        else
            local parsed_predicates = Predicates.parse_predicate(predicate_value)

            for _, pred in ipairs(parsed_predicates) do
                if pred.lua_function then
                    -- Lua function: store for post-SQL filtering
                    table.insert(lua_filters, {key = key, fn = pred.lua_function})
                else
                    -- SQL-mappable: check if notion field or prop
                    local sql_clause
                    if Predicates.is_notion_field(key) then
                        -- Notion table field: build direct WHERE clause
                        sql_clause = Predicates.build_field_clause(
                            key,
                            pred.operator,
                            pred.value,
                            escape_sql,
                            escape_sql_like
                        )
                    else
                        -- Prop: build EXISTS subquery
                        sql_clause = Predicates.build_prop_exists(
                            key,
                            pred.operator,
                            pred.value,
                            escape_sql,
                            escape_sql_like
                        )
                    end
                    table.insert(clause_parts, sql_clause)
                end
            end
        end
    end

    if #clause_parts == 0 then
        return "1=1", lua_filters  -- All conditions were Lua-only
    end

    -- Combine all clauses with AND
    return table.concat(clause_parts, " AND "), lua_filters
end

--- Build complete SELECT query
--- @param conditions table<string, any> Query conditions
--- @param escape_sql function SQL escaping function
--- @param escape_sql_like function SQL LIKE escaping function
--- @return string Complete SQL SELECT statement
--- @return table[] Array of lua_filters
local function build_select_query(conditions, escape_sql, escape_sql_like)
    local where_clause, lua_filters = build_where_clause(conditions, escape_sql, escape_sql_like)

    local query = string.format([[
        SELECT
            n.notion_id,
            n.name,
            n.created_at,
            n.updated_at,
            n.content,
            n.metadata_style,
            GROUP_CONCAT(
                json_object('key', p.key, 'value', p.value, 'sequence', p.sequence),
                ','
            ) as props_json
        FROM notions n
        LEFT JOIN props p ON n.notion_id = p.notion_id
        WHERE %s
        GROUP BY n.notion_id]], where_clause)

    return query, lua_filters
end

--- Execute query and convert rows to notions
--- @param db_context table Database context
--- @param query string SQL query
--- @param lua_filters table[] Lua filters to apply
--- @return table[] Array of notions
local function execute_and_convert(db_context, query, lua_filters)
    -- Execute query
    local result = db_context:execute(query)
    local rows = result:rows()

    -- Convert props JSON to Lua tables
    local Props = require('ghostlap.radar.layouts.reckon.modules.notions.props')
    local Notion = require('ghostlap.radar.layouts.reckon.modules.notions.notion')

    for _, row in ipairs(rows) do
        if row.props_json and row.props_json ~= '' then
            local props_json = '[' .. row.props_json .. ']'
            local ok, props_array = pcall(vim.json.decode, props_json)
            if ok then
                row.props = Props.new(props_array)
            else
                row.props = Props.new({})
            end
        else
            row.props = Props.new({})
        end
    end

    -- Convert rows to notion objects
    local notions = {}
    for _, row in ipairs(rows) do
        local lines = U.str_split(row.content, "\n")

        -- Format timestamp directly from Unix timestamp (avoid slow Date.new)
        -- Format: "YYYY-MM-DD DDD HH:MM:SS" (without brackets)
        local timestamp = os.date("%Y-%m-%d %a %H:%M:%S", row.created_at)

        local notion = Notion.new({
            notion_id = row.notion_id,
            name = row.name,
            timestamp = timestamp,
            lines = lines,
            props = row.props,
            metadata_style = row.metadata_style
        })

        table.insert(notions, notion)
    end

    -- Apply Lua filters if any
    if #lua_filters > 0 then
        local filtered = {}
        for _, notion in ipairs(notions) do
            local include = true
            for _, filter in ipairs(lua_filters) do
                local value = notion.props[filter.key]
                if not filter.fn(value) then
                    include = false
                    break
                end
            end
            if include then
                table.insert(filtered, notion)
            end
        end
        notions = filtered
    end

    return notions
end

--- Query operation for Mind
--- Fetches notions from database based on conditions
--- Requires 'repo' in Mind.memory
--- @param conditions table<string, any> Query conditions {key = value} or {key = {operator = value}}
--- @return Mind Mind with List<Notion> shape and fetched notions
function M.query(self, conditions)
    -- Get repo from memory
    local repo = self.memory.repo
    if not repo then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error("Query requires repo in memory (use Mind.from_db(repo))")
    end

    -- Get escaping functions from DTO
    local DTO = require('ghostlap.radar.layouts.reckon.modules.notions.dto')
    local escape_sql = DTO.utils.escape_sql
    local escape_sql_like = DTO.utils.escape_sql_like

    -- Build query
    local query, lua_filters = build_select_query(conditions, escape_sql, escape_sql_like)

    -- Execute and convert to notions
    local ok, notions = pcall(execute_and_convert, repo.db_context, query, lua_filters)
    if not ok then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error("Query execution failed: " .. tostring(notions))
    end

    -- Log step diagnostics
    self:LogStep({
        sql = query,
        conditions = conditions,
        result_count = #notions,
        lua_filters_count = #lua_filters
    })

    -- Extract notion IDs for navigation metadata
    local notion_ids = {}
    for _, notion in ipairs(notions) do
        table.insert(notion_ids, notion.notion_id)
    end

    -- Return Mind with notions
    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    return Mind.of(notions, Shape.parse("List<Notion>"))
        :SetS("repo", repo)  -- Preserve repo for chaining
        :WithMeta("source", "query")
        :WithMeta("source_notion_ids", notion_ids)
        :Tell(string.format("Query found %d notions", #notions))
end

return M
