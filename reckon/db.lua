local Config = require("ghostlap.radar.config")
local sqlite = require("ghostlap.sqlite")

--- @class radar.ReckonQueryResult : table
--- @field as_notions fun(self: radar.ReckonQueryResult): radar.ReckonNotion[] Convert raw database rows to notion objects
--- @field errors fun(self: radar.ReckonQueryResult): string? Get error message if query failed
--- @field rows fun(self: radar.ReckonQueryResult): radar.ReckonDBRow[] Get raw query result rows without metatable

--- @class radar.ReckonDBRow
--- @field notion_id number Unique notion identifier
--- @field name string Notion name
--- @field content string Notion content text
--- @field created_at number Unix timestamp of creation
--- @field updated_at number Unix timestamp of last update
--- @field topic? string Optional topic categorization
--- Note: Metadata is stored in the separate props table, not in notion rows

--- @class radar.ReckonDBContext
--- @field db_path string path to database
--- @field adapter SqliteAdapter SQLite adapter instance
--- @field execute fun(self: radar.ReckonDBContext, query: string, params?: any[]): radar.ReckonQueryResult
--- @field execute_safe fun(self: radar.ReckonDBContext, query: string, params?: any[]): radar.ReckonQueryResult
--- @field notions GenericDB<radar.ReckonDBRow> Typed access to notions table
local ReckonDBContext = {}
ReckonDBContext.__index = ReckonDBContext

--- @class radar.ReckonDB
--- @field db_path string path to database
local M = {}

--- Create a new ReckonQueryResult object with notion-specific functionality
--- @param data? table The query result data (array of rows)
--- @param error_msg? string Error message if query failed
--- @return radar.ReckonQueryResult
local function new_query_result(data, error_msg)
    local result = {
        _data = data or {},
        _error = error_msg
    }

    -- Set up clean API methods only
    setmetatable(result, {
        __index = function(self, key)
            -- Method access only
            if key == "as_notions" then
                return function()
                    local NotionDTO = require("ghostlap.radar.layouts.reckon.modules.notions.dto")
                    return NotionDTO.from_db_rows(self._data)
                end
            elseif key == "errors" then
                return function()
                    return self._error
                end
            elseif key == "rows" then
                return function()
                    return self._data
                end
            end
        end,
        __len = function(self)
            return #self._data
        end
    })

    return result --[[@as radar.ReckonQueryResult]]
end

--- Get database path using config resolution
--- @param state radar.State
--- @return string db_path
local function get_db_path(state)
    -- return Config.resolve_path(state, "/home/ghostlapdev/backups/reckon-20250705.db") -- for testing init_day
    return Config.resolve_path(state, "data://state/layouts/reckon/reckon.db")
end

--- Get SQL files directory path from the codebase
--- @param state radar.State
--- @return string sql_dir
local function get_sql_dir(state)
    -- Get path relative to this module's location
    local source = debug.getinfo(1, "S").source:sub(2)
    local module_dir = vim.fn.fnamemodify(source, ":h")
    return module_dir .. "/files/sql"
end

--- Initialize database schema from SQL file
--- @param db_path string Path to database
--- @param state radar.State State for path resolution
--- @return boolean success
local function init_schema(db_path, state)
    -- Ensure the directory exists
    local db_dir = vim.fn.fnamemodify(db_path, ":h")
    vim.fn.mkdir(db_dir, "p")

    local schema_file = get_sql_dir(state) .. "/schema.sql"

    -- Check if schema file exists
    if vim.fn.filereadable(schema_file) == 0 then
        error("Schema file not found: " .. schema_file)
    end

    local schema_sql = vim.fn.readfile(schema_file)
    if not schema_sql or #schema_sql == 0 then
        error("Failed to read schema file: " .. schema_file)
    end

    local result = vim.system({'sqlite3', db_path}, {
        stdin = table.concat(schema_sql, '\n'),
        text = true
    }):wait()

    if result.code ~= 0 then
        local err_logs = {
            "SQLite schema creation failed:",
            "stdout:", result.stdout or "none",
            "stderr:", result.stderr or "none",
            "code:", result.code
        }
        error(table.concat(err_logs, "\n"))
    end

    return true
end

--- Initialize database and create schema (backward compatibility)
--- @param state? radar.State State object for path resolution
--- @param db_path? string Optional custom path, otherwise uses default
--- @return boolean success
function M.init(state, db_path)
    if not state then
        error("DB.init requires state parameter for path resolution")
    end

    M.db_path = db_path or get_db_path(state)

    local success, error = pcall(init_schema, M.db_path, state)
    if not success then
        vim.notify("Schema initialization failed: " .. tostring(error), vim.log.levels.ERROR)
        return false
    end

    return true
end

--- Create a new database context instance with automatic schema initialization
--- @param db_path string Path to the database file
--- @param state? radar.State State object for path resolution (required for schema init)
--- @return radar.ReckonDBContext
function M.create_context(db_path, state)
    -- Initialize schema if database doesn't exist or is empty
    local should_init_schema = vim.fn.filereadable(db_path) == 0

    if should_init_schema then
        if not state then
            error("State parameter required for schema initialization")
        end
        init_schema(db_path, state)
    end

    local context = {
        db_path = db_path,
        adapter = sqlite.adapter(db_path),
        notions = sqlite.db(db_path, "notions", "notion_id") --[[@as GenericDB<radar.ReckonDBRow>]]
    }

    return setmetatable(context, ReckonDBContext)
end

--- Execute a raw SQL query on this database context with notion-specific result processing
--- @param query string SQL query to execute
--- @param params? any[] Optional parameters for prepared statement
--- @return radar.ReckonQueryResult results Query result with as_notions() method (empty table {} if no rows)
function ReckonDBContext:execute(query, params)
    -- Validate parameters
    if type(query) ~= "string" then
        error("db.execute: first parameter must be SQL query string, got " .. type(query))
    end

    local results, err = self.adapter:execute_safe(query, params)
    if err then
        error(string.format("SQLite error: %s\nQuery: %s", err, query))
    end

    -- Return as ReckonQueryResult with notion-specific processing
    return new_query_result(results)
end

--- Execute a raw SQL query with safe error handling
--- Returns empty result on error instead of throwing
--- @param query string SQL query to execute
--- @param params? any[] Optional parameters for prepared statement
--- @return radar.ReckonQueryResult results Query result with as_notions() method (empty table {} on error or no rows)
function ReckonDBContext:execute_safe(query, params)
    local success, result = pcall(self.execute, self, query, params)
    if success then
        return result
    else
        -- Return empty ReckonQueryResult with error message
        return new_query_result({}, tostring(result))
    end
end

-- High-level notion operations using typed interface
--- @param data table Notion data to insert
--- @return radar.ReckonDBRow
function ReckonDBContext:insert_notion(data)
    return self.notions:create(data)
end

--- @param id integer Notion ID
--- @return radar.ReckonDBRow?
function ReckonDBContext:find_notion_by_id(id)
    return self.notions:find_by_id(id)
end

--- @param conditions table WHERE conditions
--- @return radar.ReckonDBRow[]
function ReckonDBContext:find_notions_where(conditions)
    return self.notions:where(conditions)
end

--- @return radar.ReckonDBRow[]
function ReckonDBContext:find_all_notions()
    return self.notions:where({}) -- Empty conditions = all records
end

--- @param id integer Notion ID
--- @param updates table Updates to apply
--- @return boolean success
function ReckonDBContext:update_notion(id, updates)
    return self.notions:update_by_id(id, updates)
end

--- @param id integer Notion ID
--- @return boolean success
function ReckonDBContext:delete_notion(id)
    return self.notions:delete_by_id(id)
end

--- @return integer count
function ReckonDBContext:count_notions()
    return self.notions:count()
end

-- Backward compatibility functions (use module-level db_path)
--- Execute a raw SQL query (backward compatibility - uses module-level db_path)
--- @param query string SQL query to execute
--- @param state? radar.State State object for path resolution
--- @return radar.ReckonQueryResult results Query result with as_notions() method (empty table {} if no rows)
function M.execute(query, state)
    state = state or require("ghostlap.radar").state
    -- Validate parameters
    if type(query) ~= "string" then
        error("db.execute: first parameter must be SQL query string, got " .. type(query))
    end
    if type(state) ~= "table" then
        error("db.execute: second parameter must be state object, got " .. type(state))
    end

    if not M.db_path then
        M.db_path = get_db_path(state)
    end

    -- Create a temporary context for this query
    local context = M.create_context(M.db_path, state)
    return context:execute(query)
end

--- Execute a raw SQL query with safe error handling (backward compatibility)
--- Returns empty result on error instead of throwing
--- @param query string SQL query to execute
--- @param state radar.State State object for path resolution
--- @return radar.ReckonQueryResult results Query result with as_notions() method (empty table {} on error or no rows)
function M.execute_safe(query, state)
    local success, result = pcall(M.execute, query, state)
    if success then
        return result
    else
        -- Return empty ReckonQueryResult with error message
        return new_query_result({}, tostring(result))
    end
end

return M
