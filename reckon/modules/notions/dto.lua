local db = require("ghostlap.radar.layouts.reckon.db")
local Notion = require("ghostlap.radar.layouts.reckon.modules.notions.notion")
local Props = require("ghostlap.radar.layouts.reckon.modules.notions.props")
local Date = require("ghostlap.utils.dates").Date


--- @class radar.ReckonNotionDTO
--- @field db_context radar.ReckonDBContext Database context for operations
--- Data Transfer Object for converting between database and application representations of notions
local M = {}
M.__index = M


--- Create a new NotionDTO instance
--- @param db_file_path string Path to the database file (use "prod" to point to production database)
--- @return radar.ReckonNotionDTO
function M.new(db_file_path)
    if db_file_path == "prod" then
        local state = require("ghostlap.radar").state
        local Config = require("ghostlap.radar.config")
        db_file_path = Config.resolve_path(state, "data://state/layouts/reckon/reckon.db")
    end
    local self = {
        db_context = db.create_context(db_file_path)
    }
    return setmetatable(self, M)
end


--- Escape SQL strings safely
--- @param str string?
--- @return string
local function escape_sql(str)
    if not str then return '' end
    local replacement, _ = tostring(str):gsub("'", "''")
    return replacement
end


--- Escape SQL strings for LIKE queries (escapes both quotes and percent signs)
--- @param str string?
--- @return string
local function escape_sql_like(str)
    if not str then return '' end
    local replacement, _ = tostring(str):gsub("'", "''"):gsub("%%", "%%%%")
    return replacement
end


--- Convert props_json field to props array for database rows
--- @param rows table[] Array of database rows with props_json field
local function convert_props_json(rows)
    for _, row in ipairs(rows) do
        if row.props_json then
            row.props = vim.json.decode('[' .. row.props_json .. ']')
            row.props_json = nil
        end
    end
end


--=====================================================
-- Query Builders
-- These functions build SQL queries without executing them.
-- Useful for debugging and logging.
--=====================================================

--- Build SELECT query with GROUP_CONCAT for props
--- @param where_clause? string Optional WHERE clause (without the WHERE keyword)
--- @param order_clause? string Optional ORDER BY clause (without ORDER BY keyword)
--- @return string query
local function build_select_with_props_query(where_clause, order_clause)
    local query = [[
        SELECT n.notion_id, n.name, n.content, n.created_at, n.updated_at, n.topic, n.metadata_style,
               GROUP_CONCAT(
                   json_object('key', p.key, 'value', p.value, 'sequence', p.sequence),
                   ','
               ) as props_json
        FROM notions n
        LEFT JOIN props p ON n.notion_id = p.notion_id]]

    if where_clause and where_clause ~= "" then
        query = query .. "\n        WHERE " .. where_clause
    end

    query = query .. "\n        GROUP BY n.notion_id"

    if order_clause and order_clause ~= "" then
        query = query .. "\n        ORDER BY " .. order_clause
    else
        query = query .. "\n        ORDER BY p.sequence"
    end

    return query
end


--- Build INSERT query for a notion
--- @param name string
--- @param content string
--- @param created_at_unix? number
--- @return string query
local function build_insert_notion_query(name, content, created_at_unix)
    local fields = {"name", "content"}
    local values = {"'" .. escape_sql(name) .. "'", "'" .. escape_sql(content) .. "'"}

    if created_at_unix then
        table.insert(fields, "created_at")
        table.insert(values, tostring(created_at_unix))
        table.insert(fields, "updated_at")
        table.insert(values, tostring(created_at_unix))
    end

    return string.format(
        "INSERT INTO notions (%s) VALUES (%s);\nSELECT last_insert_rowid() as notion_id;",
        table.concat(fields, ", "),
        table.concat(values, ", ")
    )
end


--- Build INSERT queries for props
--- @param notion_id number
--- @param props {key: string, value: string}[]
--- @return string[] queries
local function build_insert_props_queries(notion_id, props)
    local queries = {}
    for i, prop in ipairs(props) do
        table.insert(queries, string.format(
            "INSERT INTO props (notion_id, key, value, sequence) VALUES (%d, '%s', '%s', %d)",
            notion_id,
            prop.key,
            prop.value,
            i
        ))
    end
    return queries
end


--- Build single batch INSERT query for props (multi-row VALUES for performance)
--- @param notion_id number
--- @param props {key: string, value: any, sequence?: number}[]
--- @return string query Single INSERT with multiple VALUES rows
local function build_batch_insert_props_query(notion_id, props)
    if #props == 0 then
        return ""
    end

    local value_rows = {}
    for i, prop in ipairs(props) do
        local value_str = tostring(prop.value)
        local sequence = prop.sequence or i
        table.insert(value_rows, string.format(
            "(%d, '%s', '%s', %d)",
            notion_id,
            escape_sql(prop.key),
            escape_sql(value_str),
            sequence
        ))
    end

    return string.format(
        "INSERT INTO props (notion_id, key, value, sequence) VALUES %s",
        table.concat(value_rows, ", ")
    )
end


--- Build UPDATE query for a notion
--- @param notion_id number
--- @param set_parts string[] Array of "field = value" strings
--- @return string query
local function build_update_notion_query(notion_id, set_parts)
    return string.format(
        "UPDATE notions SET %s WHERE notion_id = %d",
        table.concat(set_parts, ", "),
        notion_id
    )
end


--- Convert a database row to application notion format
--- @param row table Database row with string content and props array
--- @return radar.ReckonNotion?
function M.from_db_row(row)
    if not row then return nil end
    if vim.tbl_isempty(row) then return nil end

    --- @type radar.ReckonNotion
    local notion = Notion.new({
        notion_id = row.notion_id,
        name = row.name
    })

    -- Convert content from string to array
    if row.content then
        notion.lines = vim.split(row.content, "\n", { plain = true })
    end

    -- Convert timestamp (SQLite returns integers)
    if row.created_at then
        notion.timestamp = os.date("%Y-%m-%d %a %H:%M:%S", row.created_at) --[[@as string]]
    end

    -- Store props array with metatable for key-based access (preserves sequence)
    notion.props = Props.new(row.props or {})

    -- Store metadata style
    notion.metadata_style = row.metadata_style or "single.tight"

    return notion
end


--- Convert multiple database rows to application notions
--- @param rows table[] Array of database rows
--- @return radar.ReckonNotion[]
function M.from_db_rows(rows)
    if not rows then return {} end

    local notions = {}
    for _, row in ipairs(rows) do
        table.insert(notions, M.from_db_row(row))
    end
    return notions
end


--- Helper function to execute a query with props JOIN and conversion
--- @param self radar.ReckonNotionDTO
--- @param where_conditions string[] Array of WHERE conditions (will be OR'd together)
--- @return radar.ReckonNotion[]
local function execute_with_props(self, where_conditions)
    local where_clause = #where_conditions > 0 and table.concat(where_conditions, " OR ") or nil
    local query = build_select_with_props_query(where_clause, "p.sequence")

    local result = self.db_context:execute(query)
    local rows = result:rows()
    convert_props_json(rows)
    return result:as_notions()
end


--- Create a new notion
--- @param args {name: string, content: string, props?: radar.ReckonProp[], metadata_style?: string, timestamp?: string}
--- @return number notion_id The ID of the created notion
function M:create(args)
    -- Convert timestamp to unix timestamp if provided
    local created_at_unix = nil
    if args.timestamp then
        if type(args.timestamp) == "number" then
            created_at_unix = args.timestamp
        else
            -- Try to parse formatted timestamp using Date utility
            local ok, date_obj = pcall(Date.new, args.timestamp)
            if ok and date_obj then
                created_at_unix = date_obj.timestamp
            end
        end
    end

    -- Build dynamic INSERT query to use database defaults when values are nil
    local fields = {"name", "content"}
    local values = {"'" .. escape_sql(args.name) .. "'", "'" .. escape_sql(args.content) .. "'"}

    if created_at_unix then
        table.insert(fields, "created_at")
        table.insert(values, tostring(created_at_unix))
        table.insert(fields, "updated_at")
        table.insert(values, tostring(created_at_unix))
    end

    if args.metadata_style then
        table.insert(fields, "metadata_style")
        table.insert(values, "'" .. escape_sql(args.metadata_style) .. "'")
    end

    -- First check if record already exists
    local check_query = string.format([[
        SELECT notion_id FROM notions
        WHERE name = '%s' AND created_at = %s;
    ]],
        escape_sql(args.name),
        created_at_unix or "(SELECT unixepoch())"
    )

    local check_result = self.db_context:execute(check_query)
    local check_rows = check_result:rows()
    if #check_rows > 0 then
        -- Record already exists, return its ID without inserting
        return check_rows[1].notion_id
    end

    -- Try to insert the record
    local insert_query = string.format([[
        INSERT INTO notions (%s) VALUES (%s);
        SELECT last_insert_rowid() as notion_id;
    ]],
        table.concat(fields, ", "),
        table.concat(values, ", ")
    )

    local success, result = pcall(self.db_context.execute, self.db_context, insert_query)
    if success then
        local rows = result:rows()
        if #rows > 0 then
            local notion_id = rows[1].notion_id

            -- Insert props
            local props_to_insert = args.props

            if props_to_insert and #props_to_insert > 0 then
                for i, prop in ipairs(props_to_insert) do
                    local value_str = tostring(prop.value)
                    local prop_query = string.format(
                        "INSERT INTO props (notion_id, key, value, sequence) VALUES (%d, '%s', '%s', %d)",
                        notion_id,
                        escape_sql(prop.key),
                        escape_sql(value_str),
                        prop.sequence or i  -- use explicit sequence or fall back to array index
                    )
                    self.db_context:execute(prop_query)
                end
            end

            return notion_id
        end
    else
        if tostring(result):match("UNIQUE constraint failed") then
            -- This should rarely happen due to our pre-check, but handle it just in case
            error("Failed to insert notion: duplicate record (name: " .. args.name .. ", created_at: " .. (args.timestamp or "current time") .. ")")
        else
            error("Failed to insert notion: " .. tostring(result))
        end
    end

    error("Failed to create notion: INSERT succeeded but could not retrieve notion_id")
end


--- Fetch a single notion by ID
--- @param notion_id number
--- @return radar.ReckonNotion?
function M:fetch_by_id(notion_id)
    local where = string.format("n.notion_id = %d", notion_id)
    local query = build_select_with_props_query(where, "p.sequence")

    local result = self.db_context:execute(query)
    local rows = result:rows()
    if #rows > 0 then
        convert_props_json(rows)
        return M.from_db_row(rows[1])
    end
    return nil
end


--- Fetch multiple notions by IDs
--- @param notion_ids number[]
--- @return radar.ReckonNotion[]
function M:fetch_by_ids(notion_ids)
    if #notion_ids == 0 then
        return {}
    end
    local id_list = table.concat(notion_ids, ",")

    -- Build CASE statement to preserve order
    local case_parts = {}
    for i, id in ipairs(notion_ids) do
        table.insert(case_parts, string.format("WHEN n.notion_id = %d THEN %d", id, i))
    end
    local order_case = "CASE " .. table.concat(case_parts, " ") .. " END"

    local query = string.format([[
        SELECT n.*,
               GROUP_CONCAT(
                   json_object('key', p.key, 'value', p.value, 'sequence', p.sequence),
                   ','
               ) as props_json
        FROM notions n
        LEFT JOIN props p ON n.notion_id = p.notion_id
        WHERE n.notion_id IN (%s)
        GROUP BY n.notion_id
        ORDER BY %s, p.sequence
    ]], id_list, order_case)

    local result = self.db_context:execute(query)
    local rows = result:rows()
    convert_props_json(rows)
    return result:as_notions()
end


--- Fetch (AND) notions matching conditions
--- Array elements check for key existence, hash elements check key=value
--- Example: dto:fetch_where({"2025.06.30", type = "today", topic = "dailies"})
--- @param conditions table Mixed array/hash table of conditions
--- @return radar.ReckonNotion[]
function M:fetch_where(conditions)
    -- Parse the mixed table
    local where_parts = {}

    for k, v in pairs(conditions) do
        if type(k) == "number" then
            -- Array part: check key exists
            local key = v
            table.insert(where_parts, string.format(
                [[EXISTS (SELECT 1 FROM props WHERE props.notion_id = n.notion_id AND key = '%s')]],
                escape_sql(key)
            ))
        else
            -- Hash part: check key equals value
            table.insert(where_parts, string.format(
                [[EXISTS (SELECT 1 FROM props WHERE props.notion_id = n.notion_id AND key = '%s' AND value = '%s')]],
                escape_sql(k),
                escape_sql(tostring(v))
            ))
        end
    end

    local where_clause = #where_parts > 0 and table.concat(where_parts, " AND ") or nil
    local query = build_select_with_props_query(where_clause, "p.sequence")

    local result = self.db_context:execute(query)
    local rows = result:rows()
    convert_props_json(rows)
    return result:as_notions()
end


--- Fetch notions that have (exact-match) each of these keys
--- @param keys string[] Keys to match
--- @return radar.ReckonNotion[]
function M:fetch_with_keys(keys)
    local where_conditions = {}
    for _, key in ipairs(keys) do
        table.insert(where_conditions, string.format(
            [[EXISTS (SELECT 1 FROM props WHERE props.notion_id = n.notion_id AND key = '%s')]],
            escape_sql(key)
        ))
    end

    local where_clause = table.concat(where_conditions, " AND ")
    local query = build_select_with_props_query(where_clause, "p.sequence")

    local result = self.db_context:execute(query)
    local rows = result:rows()
    convert_props_json(rows)
    return result:as_notions()
end


--- Query notions by SQL LIKE pattern on name
--- @param pattern string SQL LIKE pattern (use % for wildcard, e.g., "/genius/actions/%")
--- @return radar.ReckonNotion[]
function M:query_by_pattern(pattern)
    local where_clause = string.format(
        "n.name LIKE '%s'",
        escape_sql(pattern)
    )

    local query = build_select_with_props_query(where_clause, "n.name ASC")

    local result = self.db_context:execute(query)
    local rows = result:rows()
    convert_props_json(rows)
    return result:as_notions()
end


--- Fetch all notions
--- @param options? table {limit?: number, order_by?: "ASC"| "DESC"} Optional options
--- @return radar.ReckonNotion[]
function M:fetch_all(options)
    options = options or {}
    local limit = options.limit or 1000
    local order_by = options.order_by or "DESC"

    local query = build_select_with_props_query(nil, string.format("n.created_at %s, p.sequence", order_by))
    query = query .. string.format("\n        LIMIT %d", limit)

    local result = self.db_context:execute(query)
    local rows = result:rows()
    convert_props_json(rows)
    return result:as_notions()
end


--- Search (OR) for notions where search phrases appear in either keys or values of props
--- @param search_phrases string[] Array of search phrases to match
--- @return radar.ReckonNotion[]
function M:search_any(search_phrases)
    if not search_phrases or #search_phrases == 0 then
        return {}
    end

    -- Build OR conditions for each search phrase
    local or_conditions = {}

    for _, phrase in ipairs(search_phrases) do
        -- Escape SQL special characters
        local escaped_phrase = phrase:gsub("'", "''"):gsub("%%", "%%%%")

        -- Search in props table for both keys and values
        table.insert(or_conditions, string.format(
            [[EXISTS (SELECT 1 FROM props WHERE props.notion_id = n.notion_id
              AND (key LIKE '%%%s%%' OR value LIKE '%%%s%%'))]],
            escaped_phrase,
            escaped_phrase
        ))
    end

    return execute_with_props(self, or_conditions)
end


--- Search (OR) for notions where search phrases appear in props keys only
--- @param search_phrases string[] Array of search phrases to match
--- @return radar.ReckonNotion[]
function M:search_keys(search_phrases)
    if not search_phrases or #search_phrases == 0 then
        return {}
    end

    -- Build OR conditions for each search phrase
    local or_conditions = {}

    for _, phrase in ipairs(search_phrases) do
        -- Escape SQL special characters
        local escaped_phrase = phrase:gsub("'", "''"):gsub("%%", "%%%%")

        -- Search in props table keys
        table.insert(or_conditions, string.format(
            [[EXISTS (SELECT 1 FROM props WHERE props.notion_id = n.notion_id
              AND key LIKE '%%%s%%')]],
            escaped_phrase
        ))
    end

    return execute_with_props(self, or_conditions)
end


--- Search (OR) for notions where search phrases appear in props values only
--- @param search_phrases string[] Array of search phrases to match
--- @return radar.ReckonNotion[]
function M:search_values(search_phrases)
    if not search_phrases or #search_phrases == 0 then
        return {}
    end

    -- Build OR conditions for each search phrase
    local or_conditions = {}

    for _, phrase in ipairs(search_phrases) do
        -- Escape SQL special characters
        local escaped_phrase = phrase:gsub("'", "''"):gsub("%%", "%%%%")

        -- Search in props table values
        table.insert(or_conditions, string.format(
            [[EXISTS (SELECT 1 FROM props WHERE props.notion_id = n.notion_id
              AND value LIKE '%%%s%%')]],
            escaped_phrase
        ))
    end

    return execute_with_props(self, or_conditions)
end


--- Update a notion
--- @param notion_id number
--- @param updates {name?: string, content?: string, metadata_style?: string, props?: radar.ReckonProp[]}
--- @return boolean success
function M:update(notion_id, updates)
    -- Validate notion_id
    if not notion_id or type(notion_id) ~= "number" then
        error("notion_id must be a number, got " .. type(notion_id))
    end

    if not updates or next(updates) == nil then
        vim.notify("No updates provided", vim.log.levels.WARN)
        return false
    end

    -- Validate update fields
    if updates.name and (type(updates.name) ~= "string") then
        -- all this validation was claude stuff and we probably don't need!
        -- but i'm not cleaning up now [2025-07-22 Tue 00:36:56] i just did jordi's flow thing
        error("Name not a string!")
    end

    local set_parts = {}

    -- Build UPDATE SET clauses
    if updates.name then
        table.insert(set_parts, string.format("name = '%s'", escape_sql(updates.name)))
    end

    if updates.content then
        table.insert(set_parts, string.format("content = '%s'", escape_sql(updates.content)))
    end

    if updates.metadata_style then
        table.insert(set_parts, string.format("metadata_style = '%s'", escape_sql(updates.metadata_style)))
    end

    -- Always update the updated_at timestamp
    table.insert(set_parts, "updated_at = unixepoch()")

    if #set_parts == 1 then
        -- Only updating timestamp, nothing else to do
        return true
    end

    local query = string.format(
        "UPDATE notions SET %s WHERE notion_id = %d",
        table.concat(set_parts, ", "),
        notion_id
    )

    local success, result = pcall(self.db_context.execute, self.db_context, query)
    if not success then
        vim.notify("Failed to update notion: " .. tostring(result), vim.log.levels.ERROR)
        return false
    end

    -- Handle props updates if provided
    if updates.props then
        -- Use transaction for atomicity and performance
        local success, err = self.db_context.adapter:transaction(function(tx)
            -- Delete existing props for this notion
            tx.add(string.format("DELETE FROM props WHERE notion_id = %d", notion_id))

            -- Insert new props in a single batch INSERT
            if #updates.props > 0 then
                local batch_insert_query = build_batch_insert_props_query(notion_id, updates.props)
                if batch_insert_query ~= "" then
                    tx.add(batch_insert_query)
                end
            end
        end)

        if not success then
            vim.notify("Failed to update props: " .. tostring(err), vim.log.levels.ERROR)
            return false
        end
    end

    return true
end


--- Batch update multiple notions in a single transaction
--- Significantly faster than calling update() repeatedly
--- @param notion_updates {notion_id: number, name?: string, content?: string, props?: table[], metadata_style?: string}[]
--- @return boolean success Whether all updates succeeded
--- @return string? error Error message if update failed
function M:batch_update(notion_updates)
    if not notion_updates or #notion_updates == 0 then
        return true, nil  -- Nothing to update
    end

    -- Use transaction for atomicity and performance (single disk sync)
    local success, err = self.db_context.adapter:transaction(function(tx)
        for _, update_spec in ipairs(notion_updates) do
            local notion_id = update_spec.notion_id
            if not notion_id or type(notion_id) ~= "number" then
                error("Each update must have a valid notion_id, got " .. type(notion_id))
            end

            -- Build notion UPDATE if any notion fields are being updated
            local set_parts = {}
            if update_spec.name then
                table.insert(set_parts, string.format("name = '%s'", escape_sql(update_spec.name)))
            end
            if update_spec.content then
                table.insert(set_parts, string.format("content = '%s'", escape_sql(update_spec.content)))
            end
            if update_spec.metadata_style then
                table.insert(set_parts, string.format("metadata_style = '%s'", escape_sql(update_spec.metadata_style)))
            end

            -- Always update timestamp
            table.insert(set_parts, "updated_at = unixepoch()")

            if #set_parts > 1 then  -- More than just timestamp
                local update_query = string.format(
                    "UPDATE notions SET %s WHERE notion_id = %d",
                    table.concat(set_parts, ", "),
                    notion_id
                )
                tx.add(update_query)
            end

            -- Handle props updates
            if update_spec.props then
                -- Delete existing props
                tx.add(string.format("DELETE FROM props WHERE notion_id = %d", notion_id))

                -- Insert new props in batch
                if #update_spec.props > 0 then
                    local batch_insert_query = build_batch_insert_props_query(notion_id, update_spec.props)
                    if batch_insert_query ~= "" then
                        tx.add(batch_insert_query)
                    end
                end
            end
        end
    end)

    if not success then
        return false, err
    end

    return true, nil
end


--- Search for notions where search phrases appear in content
--- @param search_phrases string[] Array of search phrases to match
--- @return radar.ReckonNotion[]
function M:search_content(search_phrases)
    if not search_phrases or #search_phrases == 0 then
        return {}
    end

    -- Build OR conditions for each search phrase
    local or_conditions = {}

    for _, phrase in ipairs(search_phrases) do
        -- Escape SQL special characters
        local escaped_phrase = phrase:gsub("'", "''"):gsub("%%", "%%%%")

        -- Search in content field
        table.insert(or_conditions, string.format(
            "n.content LIKE '%%%s%%'",
            escaped_phrase
        ))
    end


    return execute_with_props(self, or_conditions)
end


--- Search for notions where search phrases appear in name (using OR)
--- @param search_phrases string[] Array of search phrases to match
--- @return radar.ReckonNotion[]
function M:search_name(search_phrases)
    if not search_phrases or #search_phrases == 0 then
        return {}
    end

    -- Build OR conditions for each search phrase
    local or_conditions = {}

    for _, phrase in ipairs(search_phrases) do
        -- Escape SQL special characters
        local escaped_phrase = phrase:gsub("'", "''"):gsub("%%", "%%%%")

        -- Search in name field
        table.insert(or_conditions, string.format(
            "n.name LIKE '%%%s%%'",
            escaped_phrase
        ))
    end

    return execute_with_props(self, or_conditions)
end


--- General search with flexible field matching (AND logic)
--- Supports searching by name, timestamp, content, and/or metadata
--- @param args {name?: string, timestamp?: string, content?: string, metadata?: table<string, any>}
--- @return radar.ReckonNotion[]
--- @usage
--- -- Search by timestamp + name
--- repo:search{timestamp = "[2025-10-08 Wed 22:28:52]", name = "i am very on edge"}
--- -- Search by name only
--- repo:search{name = "genius/actions"}
--- -- Search by name + metadata
--- repo:search{name = "overview", metadata = {type = "genius.action"}}
function M:search(args)
    if not args or vim.tbl_isempty(args) then
        return {}
    end

    local where_conditions = {}

    -- Search by name (LIKE pattern)
    if args.name then
        local escaped_name = escape_sql_like(args.name)
        table.insert(where_conditions, string.format("n.name LIKE '%%%s%%'", escaped_name))
    end

    -- Search by timestamp (exact unix timestamp match)
    if args.timestamp then
        local ok, date_obj = pcall(Date.new, args.timestamp)
        if ok and date_obj then
            table.insert(where_conditions, string.format("n.created_at = %d", date_obj.timestamp))
        else
            vim.notify(string.format("Failed to parse timestamp: %s", args.timestamp), vim.log.levels.WARN)
        end
    end

    -- Search by content (LIKE pattern)
    if args.content then
        local escaped_content = escape_sql_like(args.content)
        table.insert(where_conditions, string.format("n.content LIKE '%%%s%%'", escaped_content))
    end

    -- Search by metadata (exact key=value matches)
    if args.metadata then
        for key, value in pairs(args.metadata) do
            table.insert(where_conditions, string.format(
                [[EXISTS (SELECT 1 FROM props WHERE props.notion_id = n.notion_id AND key = '%s' AND value = '%s')]],
                escape_sql(key),
                escape_sql(tostring(value))
            ))
        end
    end

    if #where_conditions == 0 then
        return {}
    end

    -- Build query with AND logic
    local where_clause = table.concat(where_conditions, " AND ")
    local query = build_select_with_props_query(where_clause, "p.sequence")

    local result = self.db_context:execute(query)
    local rows = result:rows()
    convert_props_json(rows)
    return result:as_notions()
end


--- Get a QueryBuilder instance for advanced querying
--- @return QueryBuilder QueryBuilder instance for chaining predicates
--- @usage
--- -- Find all geniuses updated after a certain date
--- dto:query()
---    :Where({type = {starts_with = "genius."}})
---    :And({updated_at = {gt = 1699999999}})
---    :OrderBy("updated_at", "DESC")
---    :Limit(10)
---    :Execute()
---    :ToArray()
function M:query()
    local Query = require('ghostlap.radar.layouts.reckon.modules.notions.query')
    return Query.new(self.db_context)
end


--- Delete a notion
--- @param notion_id number
--- @return boolean success
function M:delete(notion_id)
    -- Props will be automatically deleted via CASCADE
    local query = string.format("DELETE FROM notions WHERE notion_id = %d", notion_id)

    local success, result = pcall(self.db_context.execute, self.db_context, query)
    if not success then
        vim.notify("Failed to delete notion: " .. tostring(result), vim.log.levels.ERROR)
        return false
    end
    return true
end


--- Upsert a notion (insert or update based on unique constraint)
--- @param args {name: string, content: string, props?: radar.ReckonProp[], metadata_style?: string, timestamp?: string, notion_id?: number}
--- @return number? notion_id The ID of the inserted or updated notion
function M:upsert(args)
    -- If we have a notion_id, try to update first
    if args.notion_id then
        local success = self:update(args.notion_id, {
            name = args.name,
            content = args.content,
            props = args.props,
            metadata_style = args.metadata_style
        })

        if success then
            return args.notion_id
        end
        -- If update failed, fall through to insert
    end

    -- Try to create the notion
    return self:create(args)
end


--- Query builders for debugging and logging
--- These build SQL queries without executing them
M.queries = {
    build_select_with_props = build_select_with_props_query,
    build_insert_notion = build_insert_notion_query,
    build_insert_props = build_insert_props_queries,
    build_update_notion = build_update_notion_query,
}

--- Helper functions for query construction
M.utils = {
    escape_sql = escape_sql,
    escape_sql_like = escape_sql_like,
}


return M
