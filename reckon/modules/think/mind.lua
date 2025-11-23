--- Mind Module: Monadic cognition pipeline for thoughtstuff
--- The Mind monad wraps values with shape information, provides composable
--- operations, and manages execution context (memory, messages, metadata)
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.mind'

local Shape = require("ghostlap.radar.layouts.reckon.modules.think.shape")

local M = {}

--- @class Mind
--- @field attention any The wrapped value (current focus)
--- @field shape Shape Type descriptor
--- @field memory table Mutable context/heap that persists across operations
--- @field messages string[] Accumulated diagnostic messages
--- @field meta table For nvim integration, display and navigation metadata, event queue, more tbd.
local Mind = {}
Mind.__index = Mind


--- @class mind.Notification
--- @field key? string optional name for fire-once events
--- @field on reckon.PipelineEventName
--- @field callback fun(mind?: Mind) : any


--- MONAD PRIMITIVES ---

--- Unit/Return: Wrap a value in Mind context
--- @param value any Value to wrap
--- @param shape Shape|string Shape descriptor
--- @return Mind
function M.of(value, shape)
    if type(shape) == "string" then
        shape = Shape.parse(shape)
    elseif not shape then
        shape = Shape.infer(value)
    end

    return setmetatable({
        attention = value,
        shape = shape,
        memory = {},
        messages = {},
        meta = {}
    }, Mind)
end


--- Bind (>>=): Chain operations that return Mind
--- This is the fundamental monad operation that enables composition
--- Automatically propagates errors and nothing values
--- Mutates self in place and returns self for chaining
--- @param f function Function(value, mind) -> Mind that receives value and Mind object
--- @return Mind
function Mind:Bind(f)
    -- Short-circuit on error or nothing
    if self:IsError() or self:IsNothing() then
        return self
    end

    -- Execute the function with unwrapped value and Mind object
    local ok, result = pcall(f, self.attention, self)

    if not ok then
        -- Function threw an error, set error state on self
        self.attention = tostring(result)
        self.shape = Shape.parse("Error")
        return self
    end

    -- Ensure result is a Mind
    if getmetatable(result) ~= Mind then
        error("Bind function must return a Mind, got: " .. type(result))
    end

    -- Copy result's attention and shape to self (mutate in place)
    self.attention = result.attention
    self.shape = result.shape

    return self
end


--- FlatMap: Alias for Bind (more familiar to some)
Mind.FlatMap = Mind.Bind

--- Map operation: Transform each item in a list
--- Requires List<T> shape
--- @param fn function Function(item, mind) -> transformed_item
--- @return Mind Mind with transformed items
function Mind:Map(fn)
    local MapOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.map')
    return MapOp.map(self, fn)
end


--- ERROR MONAD ---

--- Create an error Mind
--- @param message string Error message
--- @return Mind
function M.error(message)
    return M.of(message, Shape.parse("Error"))
end


--- Internal: Set self to error state (mutates in place)
--- @param message string Error message
--- @return Mind Returns self for chaining
function Mind:_set_error(message)
    self.attention = message
    self.shape = Shape.parse("Error")
    return self
end


--- Check if Mind is in error state
--- @return boolean
function Mind:IsError()
    return self.shape:matches("Error")
end


--- Catch errors and handle them
--- Mutates self in place if in error state
--- @param handler function Function that takes error message and returns Mind
--- @return Mind
function Mind:Catch(handler)
    if not self:IsError() then
        return self
    end

    local ok, result = pcall(handler, self.attention)
    if not ok then
        return self:_set_error("Error handler failed: " .. tostring(result))
    end

    -- Copy result's state to self
    if getmetatable(result) == Mind then
        self.attention = result.attention
        self.shape = result.shape
    end

    return self
end


--- Provide fallback Mind if current is in error state
--- Copies fallback state to self if in error
--- @param fallback Mind Fallback Mind to use
--- @return Mind
function Mind:OrElse(fallback)
    if self:IsError() then
        self.attention = fallback.attention
        self.shape = fallback.shape
    end
    return self
end


--- MAYBE MONAD ---

--- Create a nothing Mind (represents absence of value)
--- @return Mind
function M.nothing()
    return M.of(nil, Shape.parse("Nothing"))
end


--- Internal: Set self to nothing state (mutates in place)
--- @return Mind Returns self for chaining
function Mind:_set_nothing()
    self.attention = nil
    self.shape = Shape.parse("Nothing")
    return self
end


--- Check if Mind represents nothing
--- @return boolean
function Mind:IsNothing()
    return self.shape:matches("Nothing") or self.attention == nil
end


--- Extract value with default if nothing
--- @param default_value any Value to return if nothing
--- @return any
function Mind:FromMaybe(default_value)
    if self:IsNothing() then
        return default_value
    end
    return self.attention
end


--- SIDE EFFECTS (mutable accumulators) ---

--- Add a diagnostic message
--- @param message string Message to add
--- @return Mind Returns self for chaining
function Mind:Tell(message)
    table.insert(self.messages, message)
    return self
end


--- Set a value and update attention to that value
--- Sets memory[key] = value and updates attention = value (mutates in place)
--- @param key string Memory key
--- @param value? any Value to store and set as attention (can be function that receives Mind)
--- @return Mind Returns self for chaining
function Mind:Set(key, value)
    -- If value is a function, call it with self to get actual value
    if type(value) == "function" then
        value = value(self)
    elseif value == nil then
        value = self.attention
    end
    self.memory[key] = value
    -- Update attention and shape in place
    self.attention = value
    self.shape = Shape.infer(value)
    return self
end


--- Set a value in memory (sidechannel only)
--- Sets memory[key] = value but doesn't update attention
--- @param key string Memory key
--- @param value any Value to store (can be function that receives Mind)
--- @return Mind Returns self for chaining
function Mind:SetS(key, value)
    -- If value is a function, call it with self to get actual value
    if type(value) == "function" then
        value = value(self)
    end
    self.memory[key] = value
    return self
end


--- Set metadata for nvim integration
--- @param key string Meta key
--- @param value any Value to store
--- @return Mind Returns self for chaining
function Mind:WithMeta(key, value)
    self.meta[key] = value
    return self
end


--- Log diagnostic data for the current step
--- Operations call this to add their specific diagnostic fields
--- @param data table Diagnostic data to merge into current step
--- @return Mind Returns self for chaining
function Mind:LogStep(data)
    local current_step = self.memory._step_counter
    if current_step and self.memory.stepd and self.memory.stepd[current_step] then
        -- Merge data into current step diagnostic entry
        for k, v in pairs(data) do
            self.memory.stepd[current_step][k] = v
        end
    end
    return self
end


--- EXTRACTORS ---

--- Get the wrapped value
--- @return any
function Mind:Attention()
    return self.attention
end


--- Get accumulated messages
--- @return string[]
function Mind:Messages()
    return self.messages
end


--- Get value from memory
--- @param key? string Optional key (if omitted, returns entire memory table)
--- @param default? any Optional default value if key not found
--- @return any
function Mind:Get(key, default)
    -- No key: return entire memory table
    if key == nil then
        return self.memory
    end

    -- Key provided: return value or default
    local value = self.memory[key]
    if value == nil then
        return default
    end
    return value
end


--- Get metadata
--- @param key? string Optional key (if omitted, returns entire meta table)
--- @return any
function Mind:Meta(key)
    if key then
        return self.meta[key]
    end
    return self.meta
end


--- Set pipeline configuration
--- Separate from meta which is UI-focused; config is for pipeline behavior
--- @param key string Config key (supports dot notation like "diagnostics.verbose")
--- @param value any Value to store
--- @return Mind Returns self for chaining
function Mind:SetConfig(key, value)
    if not self.memory._config then
        self.memory._config = {}
    end
    self.memory._config[key] = value
    return self
end


--- Get pipeline configuration
--- @param key string Config key (supports dot notation)
--- @param default? any Optional default value if key not found
--- @return any
function Mind:GetConfig(key, default)
    if not self.memory._config then
        return default
    end
    local value = self.memory._config[key]
    return value ~= nil and value or default
end


--- EVENTS ---

--- Register event callback for lifecycle point
--- @param event_name reckon.PipelineEventName Event name to listen for
--- @param callback function Function(mind) to execute when event fires
--- @param key? string Optional key for fire-once semantics
--- @return Mind Returns self for chaining
function Mind:On(event_name, callback, key)
    if not self.meta.events then
        self.meta.events = {}
    end

    local event_key = key or ("event_" .. tostring({}):sub(8)) -- unique key if not provided
    self.meta.events[event_key] = {
        on = event_name,
        key = key,
        callback = callback
    }
    return self
end

--- Fire all events registered for a lifecycle point
--- Executes callbacks and removes keyed events (fire-once)
--- @param event_name reckon.PipelineEventName Event name to fire
--- @return Mind Returns self for chaining
function Mind:Fire(event_name)
    if not self.meta.events then
        return self
    end

    local to_remove = {}
    for key, notification in pairs(self.meta.events) do
        if notification.on == event_name then
            -- Safe execution - don't break pipeline on callback error
            local success, err = pcall(notification.callback, self)
            if not success then
                vim.notify(
                    string.format("Event callback '%s' failed: %s", key, err),
                    vim.log.levels.WARN
                )
            end

            -- Mark keyed events for removal (fire-once)
            if notification.key then
                table.insert(to_remove, key)
            end
        end
    end

    -- Remove fired keyed events
    for _, key in ipairs(to_remove) do
        self.meta.events[key] = nil
    end

    return self
end

--- Fire all "flush" events (common lifecycle point)
--- Sugar for :Fire("flush")
--- @return Mind Returns self for chaining
function Mind:Flush()
    return self:Fire("flush")
end


--- UTILITIES ---

--- Copy context (memory, messages, meta) from another Mind
--- Internal use for propagating context through Bind chains
--- @param source Mind Source Mind to copy from
--- @return Mind Returns self
function Mind:_copy_context(source)
    -- Merge memory (new values override)
    for k, v in pairs(source.memory) do
        if self.memory[k] == nil then
            self.memory[k] = v
        end
    end

    -- Append messages
    for _, msg in ipairs(source.messages) do
        table.insert(self.messages, msg)
    end

    -- Merge meta (new values override)
    for k, v in pairs(source.meta) do
        if self.meta[k] == nil then
            self.meta[k] = v
        end
    end

    return self
end


--- Create a Mind with database context
--- @param repo any Repository/DTO instance for database operations
--- @return Mind
function M.from_db(repo)
    return M.of(nil, Shape.empty())
        :SetS("repo", repo)
end


--- Execute operation with automatic step tracking
--- Wraps operation execution to provide automatic diagnostics infrastructure
--- @param operation_name string Name of the operation for diagnostics
--- @param operation_fn function The actual operation function to call
--- @return Mind Result from operation
function Mind:_execute_operation(operation_name, operation_fn, ...)
    -- Auto-increment step counter
    local step_num = (self.memory._step_counter or 0) + 1
    self.memory._step_counter = step_num

    -- Initialize stepd table if needed
    if not self.memory.stepd then
        self.memory.stepd = {}
    end

    -- Initialize step diagnostic entry
    self.memory.stepd[step_num] = {
        operation = operation_name,
        timestamp = os.time()
    }

    -- TODO: Fire before_op event (hook point for: caching, auth, progress, etc.)

    -- Execute operation
    local result = operation_fn(self, ...)

    -- TODO: Fire after_op event (hook point for: metrics, caching, notifications, etc.)

    -- Ensure step tracking context is propagated to result Mind
    -- Operations return new Mind objects, so we need to copy stepd/_step_counter
    if getmetatable(result) == Mind then
        result = result:_copy_context(self)
    end

    return result
end


--- OPERATIONS (delegate to operation modules) ---

--- Query operation: Fetch notions from database
--- Requires 'repo' in Mind.memory (use Mind.from_db(repo))
---
--- **Available operators:**
---   - exact: Exact match (default if value is primitive)
---   - contains: LIKE '%value%'
---   - not_contains: NOT LIKE '%value%'
---   - starts_with: LIKE 'value%'
---   - ends_with: LIKE '%value'
---   - gt: Greater than
---   - gte: Greater than or equal
---   - lt: Less than
---   - lte: Less than or equal
---   - in_array: IN (val1, val2, ...)
---   - not_in: NOT IN (val1, val2, ...)
---   - function: Lua predicate for post-query filtering
---
--- **Boolean operators:**
---   - AND: {AND = {cond1, cond2, ...}} (implicit if multiple keys)
---   - OR: {OR = {cond1, cond2, ...}}
---   - NOT: {NOT = condition}
---
--- **KEYS operator:**
---   Filter notions by prop key patterns (SQL-level)
---   - KEYS = "topic" -- exact key match
---   - KEYS = {contains = "domain"} -- keys containing "domain"
---   - KEYS = {OR = {{"topic"}, {contains = "domain"}}} -- topic OR contains domain
---   - KEYS = {starts_with = "meta_"} -- keys starting with "meta_"
---
--- **Notion fields vs Props:**
---   - Fields: notion_id, name, content, created_at, updated_at, metadata_style
---   - Everything else is treated as a prop key
---
--- **Examples:**
---   Simple: {type = "today"} -- exact match on prop
---   Operator: {name = {contains = "devlog"}}
---   Multiple: {type = "today", date = {gte = "2025-11-01"}}
---   Boolean: {OR = {{type = "today"}, {type = "agenda"}}}
---   In array: {notion_id = {in_array = {1, 2, 3}}}
---   Lua filter: {date = function(val) return val:match("^2025") end}
---   Key filter: {KEYS = {contains = "domain"}} -- notions with any prop key containing "domain"
---   Combined: {type = "devlog", KEYS = {OR = {{"topic"}, {starts_with = "domain_"}}}}
---
--- @param conditions table Query conditions
--- @return Mind Mind with List<Notion> shape and source_notion_ids in meta
function Mind:Query(conditions)
    local QueryOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.query')
    return self:_execute_operation("Query", QueryOp.query, conditions)
end


--- Filter operation: Filter items based on predicate
--- Requires List<T> shape
---
--- **Standard filtering:**
---   Function predicate or boolean logic (AND/OR/NOT)
---
--- **KEYS operator (List<Notion> only):**
---   Filter props by key patterns (in-memory)
---   - {KEYS = "topic"} -- exact key match
---   - {KEYS = {contains = "domain"}} -- keys containing "domain"
---   - {KEYS = {OR = {{"topic"}, {contains = "domain"}}}} -- topic OR contains domain
---   - {KEYS = {pattern = "^meta_"}} -- Lua pattern matching
---
--- @param predicate function|table Function(item, mind) -> boolean or {AND/OR/NOT = ...} or {KEYS = ...}
--- @return Mind Mind with filtered items
function Mind:Filter(predicate)
    local FilterOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.filter')
    return self:_execute_operation("Filter", FilterOp.filter, predicate)
end


--- FilterKeys operation: Filter props by key patterns
--- Requires List<Notion> shape
--- Filters the props of each notion based on key matching predicates
---
--- **Available operators:**
---   - exact: Exact match (default if value is primitive)
---   - contains: Key contains substring (plain text, not pattern)
---   - not_contains: Key does not contain substring
---   - starts_with: Key starts with prefix
---   - ends_with: Key ends with suffix
---   - pattern: Lua pattern matching
---   - in_array: Key in array
---   - not_in: Key not in array
---   - function: Lua predicate for custom matching
---
--- **Boolean operators:**
---   - AND: {AND = {cond1, cond2, ...}}
---   - OR: {OR = {cond1, cond2, ...}}
---   - NOT: {NOT = condition}
---
--- **Examples:**
---   Simple: "topic" -- exact match for key "topic"
---   Operator: {contains = "domain"} -- keys containing "domain"
---   Multiple: {OR = {{"topic"}, {contains = "domain"}}} -- topic OR contains domain
---   Pattern: {pattern = "^meta_"} -- keys starting with "meta_"
---   Function: function(key) return key:match("^%d") end -- keys starting with digit
---
--- @param conditions table|string|function Key matching conditions
--- @return Mind Mind with notions containing only matching props
function Mind:FilterKeys(conditions)
    local FilterKeysOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.filter_keys')
    return self:_execute_operation("FilterKeys", FilterKeysOp.filter_keys, conditions)
end


--- GroupBy operation: Group items by key selector
--- Requires List<T> shape
--- @param key_selector function Function that takes (item, mind) and returns grouping key
--- @return Mind Mind with List<Group> where Group = {key, items}
function Mind:GroupBy(key_selector)
    local GroupByOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.group_by')
    return self:_execute_operation("GroupBy", GroupByOp.group_by, key_selector)
end


--- Sort operation: Sort items using comparator
--- Requires List<T> shape
--- @param comparator function Function that takes (a, b, mind) and returns boolean (a < b)
--- @return Mind Mind with sorted items
function Mind:Sort(comparator)
    local SortOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.sort')
    return self:_execute_operation("Sort", SortOp.sort, comparator)
end


--- Take operation: Take first N items
--- Requires List<T> shape
--- @param n number Number of items to take
--- @return Mind Mind with first N items
function Mind:Take(n)
    local TakeOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.take')
    return self:_execute_operation("Take", TakeOp.take, n)
end


--- Skip operation: Skip first N items
--- Requires List<T> shape
--- @param n number Number of items to skip
--- @return Mind Mind with remaining items
function Mind:Skip(n)
    local SkipOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.skip')
    return self:_execute_operation("Skip", SkipOp.skip, n)
end


--- Count operation: Get number of items in List
--- Requires List<T> shape
--- @return Mind Mind with attention=number, shape=Number
function Mind:Count()
    local CountOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.count')
    return self:_execute_operation("Count", CountOp.count)
end


--- First operation: Get first item from List
--- Requires List<T> shape
--- Returns Nothing if list is empty
--- @return Mind Mind with first item (or Nothing)
function Mind:First()
    local FirstOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.first')
    return self:_execute_operation("First", FirstOp.first)
end


--- At operation: Get item at specific index
--- Requires List<T> shape
--- @param index number 1-based index
--- @return Mind Mind with item at index (or Nothing if out of bounds)
function Mind:At(index)
    local AtOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.at')
    return self:_execute_operation("At", AtOp.at, index)
end


--- IsEmpty operation: Check if List is empty
--- Requires List<T> shape
--- @return Mind Mind with attention=boolean, shape=Boolean
function Mind:IsEmpty()
    local IsEmptyOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.is_empty')
    return self:_execute_operation("IsEmpty", IsEmptyOp.is_empty)
end


--- Names operation: Extract notion names
--- Requires List<Notion> shape
--- @return Mind Mind with attention=string[], shape=List<String>
function Mind:Names()
    local NamesOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.names')
    return self:_execute_operation("Names", NamesOp.names)
end


--- Ids operation: Extract notion IDs
--- Requires List<Notion> shape
--- @return Mind Mind with attention=number[], shape=List<Number>
function Mind:Ids()
    local IdsOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.ids')
    return self:_execute_operation("Ids", IdsOp.ids)
end


--- Log operation: Side-effect logging during pipeline
--- Always adds message to Mind.messages, optionally outputs to vim
--- @param message string|function String literal or function(mind) -> string
--- @param opts? {print?: boolean, log_level: vim.log.levels, notify: boolean?}
--- @return Mind Returns same Mind for chaining (non-terminal)
function Mind:Log(message, opts)
    local LogOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.log')
    return self:_execute_operation("Log", LogOp.log, message, opts)
end


--- Table operation: Format items as aligned plaintext table
--- Requires List<T> shape
--- @param opts? table|string[] Options or column names
---   - cols?: string[]|"all_keys"|function Column specification
--- @return Mind Mind with attention=string[], shape=List<String>
function Mind:Table(opts)
    local TableOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.table')
    return self:_execute_operation("Table", TableOp.table, opts)
end


--- Iter operation: Create iterator for List items
--- Requires List<T> shape
--- Returns iterator function for use in for loops (not wrapped in Mind)
--- @return function Iterator function
function Mind:Iter()
    local IterOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.iter')
    return self:_execute_operation("Iter", IterOp.iter)
end


--- ToArray operation: Extract List items as plain array
--- Requires List<T> shape
--- Returns plain array (not wrapped in Mind) - terminal operation
--- Note: Usually just use :Attention() instead
--- @return table Array of items
function Mind:ToArray()
    local ToArrayOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.to_array')
    return self:_execute_operation("ToArray", ToArrayOp.to_array)
end


--- Distinct operation: Remove duplicates from List
--- Requires List<T> shape
--- @param key_fn? function Optional key selector function(item, mind) -> key
--- @return Mind Mind with distinct items
function Mind:Distinct(key_fn)
    local DistinctOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.distinct')
    return self:_execute_operation("Distinct", DistinctOp.distinct, key_fn)
end


--- Flatten operation: Flatten one level of nesting
--- Requires List<List<T>> shape
--- @return Mind Mind with flattened list
function Mind:Flatten()
    local FlattenOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.flatten')
    return self:_execute_operation("Flatten", FlattenOp.flatten)
end


--- FlatMap operation: Map then flatten
--- Requires List<T> shape
--- @param fn function Function(item, mind) -> array
--- @return Mind Mind with flattened mapped results
function Mind:FlatMap(fn)
    local FlatMapOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.flat_map')
    return self:_execute_operation("FlatMap", FlatMapOp.flat_map, fn)
end


--- Any operation: Check if any item matches predicate
--- Requires List<T> shape
--- @param predicate function Function(item, mind) -> boolean
--- @return Mind Mind with attention=boolean, shape=Boolean
function Mind:Any(predicate)
    local AnyOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.any')
    return self:_execute_operation("Any", AnyOp.any, predicate)
end


--- All operation: Check if all items match predicate
--- Requires List<T> shape
--- @param predicate function Function(item, mind) -> boolean
--- @return Mind Mind with attention=boolean, shape=Boolean
function Mind:All(predicate)
    local AllOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.all')
    return self:_execute_operation("All", AllOp.all, predicate)
end


--- Reduce operation: Fold/reduce list to single value
--- Requires List<T> shape
--- @param fn function Function(accumulator, item, mind) -> new_accumulator
--- @param initial any Initial accumulator value
--- @return Mind Mind with reduced value
function Mind:Reduce(fn, initial)
    local ReduceOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.reduce')
    return self:_execute_operation("Reduce", ReduceOp.reduce, fn, initial)
end


--- Find operation: Find first item matching predicate
--- Requires List<T> shape
--- @param predicate function Function(item, mind) -> boolean
--- @return Mind Mind with found item or Nothing
function Mind:Find(predicate)
    local FindOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.find')
    return self:_execute_operation("Find", FindOp.find, predicate)
end


--- WithNavigation operation: Enable <CR> navigation from output table rows
--- Requires source_notion_ids in meta (from Query)
--- Enables genius context keymaps for navigating to notions
--- @return Mind Returns self for chaining
function Mind:WithNavigation()
    local WithNavigationOp = require('ghostlap.radar.layouts.reckon.modules.think.operations.with_navigation')
    return self:_execute_operation("WithNavigation", WithNavigationOp.with_navigation)
end


--- Debug representation
--- @return string
function Mind:__tostring()
    local attention_str = vim.inspect(self.attention, {depth = 1})
    return string.format(
        "Mind{shape=%s, attention=%s, messages=%d, memory_keys=%s}",
        tostring(self.shape),
        attention_str,
        #self.messages,
        vim.inspect(vim.tbl_keys(self.memory))
    )
end

return M
