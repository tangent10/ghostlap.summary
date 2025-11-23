local U = require("ghostlap.utils")
local ParserBase = require("ghostlap.radar.layouts.reckon.modules.parsing.parser_base")
local lexer = require("ghostlap.radar.layouts.reckon.modules.notions.genius.notions.lexer")
local Notion = require("ghostlap.radar.layouts.reckon.modules.notions.notion")
local Align = require("mystuff.align")

--- Token-based parser for Reckon notions
--- @class radar.notions.Parser : radar.parsing.ParserBase
--- @field tokens radar.parsing.Token[]
--- @field lines string[] File content string split into newlines and consumed as each chunk gets added to a notion
--- @field pos integer Current position in token array
local M = setmetatable({}, { __index = ParserBase })
M.__index = M

--- @class radar.NotionParserAcc
--- @field notion? radar.PartialNotion
--- @field content_start_line integer Content line start pointer for slicing content on completion
--- @field parser radar.notions.Parser

--- @class radar.PartialNotion : radar.ReckonNotion
--- @field timestamp? string Formatted timestamp (nullable during construction)
--- @field name? string Notion name (nullable during construction)


--- @return radar.PartialNotion
local function new_notion()
    return Notion.new({
        name = "",
        lines = {}
    }) --[[@as radar.PartialNotion]]
end


--- @param tokens radar.parsing.Token[]
--- @param content string
--- @return radar.notions.Parser
function M:new(tokens, content)
    local instance = ParserBase.new(self, tokens) --[[@as radar.notions.Parser]]
    instance.lines = vim.split(content, "\n", { plain = true })
    instance.lines = U.str_to_lines(content)
    return instance
end


--- Parse all notions from token stream
--- @return radar.ReckonNotion[], string?
function M:parse_notions()
    local notions = {}
    local acc = {
        notion = nil,
        content_start_line = 1,
        parser = self
    }

    while self:current() and not self:is_at("EOF") do
        local token = self:current()
        assert(token, "token should never be nil")

        if token.token_type == "UNKNOWN" then
            -- Fail immediately on any UNKNOWN token with descriptive error
            if token.value:match("`{`") then
                return {}, string.format("Nested braces not allowed at line %d -- %s", token.line, vim.inspect(self, {newline=""}))
            elseif token.value:match("`}`") and token.value:match("CLOSE_BRACE") then
                -- Empty metadata block case
                return {}, string.format("Empty metadata block at line %d", token.line)
            elseif token.value:match("`%%`") then
                -- Missing timestamp before name
                return {}, string.format("Missing timestamp before name at line %d", token.line)
            else
                -- Generic UNKNOWN token - extract what was expected
                local expected = token.value:match("available:{([^}]+)}")
                if expected then
                    return {}, string.format("Invalid syntax at line %d: unexpected character, expected one of %s",
                    token.line, expected)
                else
                    return {}, string.format("Invalid syntax at line %d: %s", token.line, token.value)
                end
            end
        end

        local handler = M.TOKEN_HANDLERS[token.token_type]


        if handler then
            local success, err = handler(token, notions, acc)
            if not success then
                return {}, err
            end
        else
            return {}, string.format("No handler for token type : " .. token.token_type)
        end
    end

    -- Complete the last notion if exists
    if acc.notion then
        local completed, err = M.complete_notion(acc)
        if err then
            return notions, err
        end
        if completed then
            table.insert(notions, completed)
        end
    end

    return notions
end


--- Complete a notion by extracting its content
--- @param acc radar.NotionParserAcc
--- @return radar.ReckonNotion? notion
--- @return string? error
function M.complete_notion(acc)
    if not acc.notion then
        return nil, "No notion to complete"
    end

    -- Extract content from the original string
    -- assert(acc.header_lines > 0, "missing timestamp! : " .. vim.inspect(acc, {newline=""}))
    -- if acc.header_lines > 0 then
    -- Split content into lines and skip header lines

    -- Skip header lines and build content
    local current_token = acc.parser:current() -- current token should be the next one we look at? so we (- 1) its current line
    local end_line
    if current_token then
        if current_token.token_type == "EOF" then
            end_line = current_token.line
        else
            end_line = current_token.line - 1
        end
    else
        -- so since we have EOFs, should never be nil i guess, but can't hurt!
        end_line = #acc.parser.lines
    end
    -- local end_line = (current_token and current_token.line) or #acc.parser.lines
    acc.notion.lines = U.tbl_slice(acc.parser.lines, acc.content_start_line, end_line)

    -- claude added [2025-07-30 Wed 02:36:38] suppose we can keep
    -- Remove all but single final trailing empty lines
    while #acc.notion.lines > 0 and acc.notion.lines[#acc.notion.lines] == "" and acc.notion.lines[#acc.notion.lines - 1] == "" do
        table.remove(acc.notion.lines)
    end

    -- Validate before returning
    if not acc.notion.timestamp then
        return nil, "Notion missing timestamp"
    end

    -- Set default topic if not specified
    if not acc.notion.props.topic then
        acc.notion.props.topic = "general"
    end

    return acc.notion --[[@as radar.ReckonNotion]], nil
end

--- Token handler function type                                                                                           success  error?
--- @alias NotionTokenHandler fun(token: radar.parsing.Token, notions: radar.ReckonNotion[], acc: radar.NotionParserAcc): boolean, string?

--- Token handlers table
--- @type table<string, NotionTokenHandler>
M.TOKEN_HANDLERS = {
    TIMESTAMP_INIT = function(token, notions, acc)
        -- Complete previous notion if exists
        if acc.notion then
            local completed, err = M.complete_notion(acc)
            if err then
                return false, err
            end
            if completed then
                table.insert(notions, completed)
            end
        end

        -- Start new notion
        acc.notion = new_notion()
        acc.notion.timestamp = token.value:match("%[([^%]]+)%]")
        acc.content_start_line = token.line + 1 -- look after me!

        acc.parser:advance()
        return true
    end,

    NAME = function(token, _, acc)
        if not acc.notion then
            -- Skip name without notion context
            acc.parser:advance()
            return true
        end

        if acc.notion.name and acc.notion.name ~= "" then
            return false, string.format("Duplicate name at line %d: notion already has name '%s'", token.line, acc.notion.name)
        end

        -- Remove "% " prefix
        acc.notion.name = token.value:sub(3)
        -- acc.header_lines = math.max(acc.header_lines, token.line)  -- Track the highest line number
        acc.content_start_line = token.line + 1 -- now look after me!

        acc.parser:advance()
        return true
    end,

    NOTION_ID = function(token, _, acc)
        if not acc.notion then
            -- Skip id without notion context
            acc.parser:advance()
            return true
        end

        if acc.notion.notion_id then
            return false, string.format("Duplicate notion_id at line %d: notion already has id %d",
            token.line, acc.notion.notion_id)
        end

        -- Extract numeric ID from "id#123" format
        local id = token.value:match("id#(%d+)")
        if id then
            acc.notion.notion_id = tonumber(id)
        end
        -- acc.header_lines = math.max(acc.header_lines, token.line)  -- Track the highest line number
        acc.content_start_line = token.line + 1 -- now look after me!

        acc.parser:advance()
        return true
    end,

    OPEN_BRACE = function(_, _, acc)
        if not acc.notion then
            -- Skip metadata without notion context
            acc.parser:advance()
            return true
        end

        -- Parse metadata block
        local props_array, metadata_style, err = acc.parser:parse_metadata()
        if err then
            return false, err
        end

        -- Merge props array into existing props (multiple metadata blocks per notion)
        for _, prop in ipairs(props_array) do
            table.insert(acc.notion.props, prop)
        end

        -- Store the detected style (last block wins if multiple blocks)
        acc.notion.metadata_style = metadata_style

        -- Update content_start_line to start AFTER the close brace
        -- parse_metadata advanced past CLOSE_BRACE, so look at previous token
        local prev_token = acc.parser.tokens[acc.parser.pos - 1]
        if prev_token and prev_token.token_type == "CLOSE_BRACE" then
            acc.content_start_line = prev_token.line + 1
        end

        -- parse_metadata handles its own token advancement
        return true
    end,

    -- Default handlers for tokens we just skip
    NEWLINE = function(_, _, acc)
        acc.parser:advance()
        return true
    end,

    SPACE = function(_, _, acc)
        acc.parser:advance()
        return true
    end,

    CONTENT = function(_, _, acc)
        acc.parser:advance()
        return true
    end,

    HEREDOC_START = function(_, _, acc)
        -- Heredoc delimiters are kept in content (not stripped)
        acc.parser:advance()
        return true
    end,

    HEREDOC_CONTENT = function(_, _, acc)
        -- Heredoc content lines are kept as-is
        acc.parser:advance()
        return true
    end,

    HEREDOC_END = function(_, _, acc)
        -- Heredoc end delimiter is kept in content (not stripped)
        acc.parser:advance()
        return true
    end,
}


--- Detect metadata style from tokens between open and close brace
--- @param tokens radar.parsing.Token[]
--- @param open_brace_idx integer
--- @param close_brace_idx integer
--- @return string style
function M.detect_metadata_style(tokens, open_brace_idx, close_brace_idx)
    -- 1. Check for any NEWLINE between braces (single vs multi)
    local has_newline = false
    for i = open_brace_idx + 1, close_brace_idx - 1 do
        if tokens[i].token_type == "NEWLINE" then
            has_newline = true
            break
        end
    end

    local line_style = has_newline and "multi" or "single"

    -- 2. Find first COLON and check for preceding SPACE (tight vs wide)
    local spacing_style = "tight"  -- default for tag-only metadata or no colons
    for i = open_brace_idx + 1, close_brace_idx - 1 do
        if tokens[i].token_type == "COLON" then
            if i > 1 and tokens[i-1].token_type == "SPACE" then
                spacing_style = "wide"
            end
            break  -- only check first colon
        end
    end

    return line_style .. "." .. spacing_style
end


--- Parse metadata block starting at current OPEN_BRACE
--- @return radar.ReckonProp[] props_array
--- @return string metadata_style
--- @return string? error
function M:parse_metadata()
    local props_array = {}
    local sequence = 1
    local current_token = self:current()
    local start_line = current_token and current_token.line or 0
    local open_brace_idx = self.pos

    -- Consume opening brace
    if not self:consume("OPEN_BRACE") then
        return props_array, "single.tight", "Expected OPEN_BRACE"
    end

    -- Skip optional whitespace after brace
    self:skip_whitespace()

    -- Parse until closing brace (lexer guarantees no nested braces)
    while self:current() and not self:is_at("CLOSE_BRACE") and not self:is_at("EOF") do
        local token = self:current()

        if self:is_at("OPEN_BRACE") then
            -- This should never happen due to lexer constraints, but safety check
            if token then
                return props_array, "single.tight", string.format("Unexpected nested brace at line %d -- %s", token.line, vim.inspect(self, {newline=""}))
            else
                return props_array, "single.tight", "Unexpected nested brace"
            end

        elseif self:is_at("KEY") then
            -- Parse key-value pair or standalone key
            local key = token and token.value
            if not key then
                self:advance()
            else
                self:advance()

                -- Skip optional spaces
                while self:is_at("SPACE") do
                    self:advance()
                end

                if self:is_at("COLON") then
                    -- Key-value pair
                    self:advance()
                    -- Skip optional spaces after colon
                    while self:is_at("SPACE") do
                        self:advance()
                    end

                    if self:is_at("VALUE") then
                        local value_token = self:current()
                        if value_token then
                            local value = value_token.value
                            -- Try to convert numeric strings
                            local num = tonumber(value)
                            if num then
                                value = num
                            end
                            -- Add to props array with sequence
                            table.insert(props_array, {
                                key = key,
                                value = value,
                                sequence = sequence
                            })
                            sequence = sequence + 1
                        end
                        self:advance()
                    else
                        -- No value after colon - this is an error
                        local current_err_token = self:current()
                        local line_num = current_err_token and current_err_token.line or 0
                        return props_array, "single.tight", string.format("Empty value after colon for key '%s' at line %d", key, line_num)
                    end
                else
                    -- Standalone key (tag) - value is true for tags
                    -- Add to props array with true value (true = empty string in DB)
                    table.insert(props_array, {
                        key = key,
                        value = true,
                        sequence = sequence
                    })
                    sequence = sequence + 1
                end
            end

        elseif self:is_at("STAR") then
            -- Metadata separator, just skip
            self:advance()

        elseif self:is_at("NEWLINE") or self:is_at("SPACE") then
            -- Skip whitespace
            self:advance()

        elseif self:is_at("TIMESTAMP_INIT") then
            -- Hit next notion before closing brace - don't consume the timestamp
            -- so it can be processed as the start of the next notion
            return props_array, "single.tight", string.format("Unclosed metadata block starting at line %d", start_line)

        else
            -- Check for UNKNOWN tokens which indicate lexer errors
            if self:is_at("UNKNOWN") then
                local unknown_token = self:current()
                if unknown_token and unknown_token.value:match("`{`") then
                    -- Nested open brace
                    return props_array, "single.tight", string.format("Nested braces not allowed at line %d -- %s", unknown_token.line, vim.inspect(self, {newline=""}))
                elseif unknown_token and unknown_token.value:match("`}`") then
                    -- Closing brace in wrong context (empty metadata) - treat as unclosed
                    return props_array, "single.tight", string.format("Unclosed metadata block starting at line %d", start_line)
                else
                    -- Other invalid characters in metadata - this means unclosed metadata
                    -- since we're getting characters that shouldn't be in metadata
                    return props_array, "single.tight", string.format("Unclosed metadata block starting at line %d", start_line)
                end
            end
            -- Skip other unexpected tokens
            self:advance()
        end
    end

    -- If we exit the loop without finding CLOSE_BRACE, metadata is unclosed
    if not self:is_at("CLOSE_BRACE") then
        return props_array, "single.tight", string.format("Unclosed metadata block starting at line %d", start_line)
    end

    -- Track closing brace position before consuming
    local close_brace_idx = self.pos

    -- Consume the closing brace
    self:advance()

    -- Detect metadata style based on tokens between braces
    local metadata_style = M.detect_metadata_style(self.tokens, open_brace_idx, close_brace_idx)

    return props_array, metadata_style, nil
end


--- Main entry point for parsing -- USE THIS FOR NOTIONS, i don't remember about the parser:run base stuff still
--- @param tokens radar.parsing.Token[]
--- @param content string
--- @return radar.ReckonNotion[], string?
function M.parse(tokens, content)
    if not tokens then
        return {}, "no tokens! received content:\n" .. content
    end
    -- if tokens[1].type ~= "TIMESTAMP_INIT" then
    --     return {}, "First token must be timestamp init, but received: " .. vim.inspect(tokens[1], {newline=""})
    -- end
    local parser = M:new(tokens, content)
    return parser:parse_notions()
end


--- Parse metadata from a string (handles both : and * or , separators)
--- @param metadata_str string
--- @param metadata table
function M.parse_inline_metadata(metadata_str, metadata)
    -- Split by commas or stars (metadata separator)
    for item in metadata_str:gmatch("[^*]+") do
        item = item:gsub("^%s+", ""):gsub("%s+$", "")
        local key, value = item:match("^([^:]+):(.*)$")
        if key then
            key = key:gsub("^%s+", ""):gsub("%s+$", "")
            value = value:gsub("^%s+", ""):gsub("%s+$", "")
            metadata[key] = value
        else
            -- Tag (valueless key)
            metadata[item] = true
        end
    end
end


--- Format notes back into .rk format :: Notion[] -> string[]
--- @param notes radar.ReckonNotion[]
--- @param opts? {leftpad?: number}
--- @return string[]
function M.write_notions(notes, opts)
    opts = opts or {}
    local lines = {}

    for _, note in ipairs(notes) do
        local note_lines = M.write_single_notion(note, opts)
        for _, line in ipairs(note_lines) do
            table.insert(lines, line)
        end
    end

    return lines
end



--- Format metadata props into string lines based on style
--- @param props radar.ReckonProp[]
--- @param style string (single.tight|single.wide|multi.tight|multi.wide)
--- @return string[]
function M.format_metadata(props, style)
    -- Sort props by sequence
    local sorted_props = vim.deepcopy(props)
    table.sort(sorted_props, function(a, b) return a.sequence < b.sequence end)

    local is_multiline = style:match("^multi")
    local is_wide = style:match("wide$")

    if is_multiline then
        -- Multiline format
        local md_lines = {"  {"}

        for _, prop in ipairs(sorted_props) do
            -- Key-value pair
            if prop.value == "" then
                table.insert(md_lines, string.format("    %s", prop.key))
            else
                if is_wide then
                    table.insert(md_lines, string.format("    %s : %s", prop.key, prop.value))
                else
                    table.insert(md_lines, string.format("    %s:%s", prop.key, prop.value))
                end
            end
        end

        table.insert(md_lines, "  }")

        -- Apply alignment for wide multiline
        if is_wide then
            md_lines = Align.align_lines(md_lines, 3)
        end

        return md_lines
    else
        -- Single-line format
        local parts = {}
        if is_wide then
            table.insert(parts, "  { ")
        else
            table.insert(parts, "  {")
        end

        for i, prop in ipairs(sorted_props) do
            -- Key-value pair
            local kv_str
            if prop.value == "" then
                kv_str = prop.key
            else
                if is_wide then
                    kv_str = string.format("%s : %s", prop.key, prop.value)
                else
                    kv_str = string.format("%s:%s", prop.key, prop.value)
                end
            end

            if i < #sorted_props then
                table.insert(parts, kv_str .. " * ")
            else
                if is_wide then
                    table.insert(parts, kv_str .. " ")
                else
                    table.insert(parts, kv_str)
                end
            end
        end

        table.insert(parts, "}")

        return {table.concat(parts, "")}
    end
end


--- Format a single note for display :: Notion -> string[]
--- @param note radar.ReckonNotion
--- @param opts? {leftpad?: number}
--- @return string[]
function M.write_single_notion(note, opts)
    opts = opts or {}

    local lines = {}

    -- Add timestamp first
    if note.timestamp then
        local ts_str = "[" .. note.timestamp .. "]"
        local leftpad = opts.leftpad or 48
        table.insert(lines, string.rep(" ", leftpad) .. ts_str)
    end

    -- Add name after timestamp
    if note.name then
        table.insert(lines, "% " .. note.name)
    end

    if note.notion_id then
        table.insert(lines, string.format("  id#%d", note.notion_id))
    end

    -- Format metadata from props array
    if note.props and #note.props > 0 then
        local metadata_lines = M.format_metadata(note.props, note.metadata_style or "single.tight")
        for _, md_line in ipairs(metadata_lines) do
            table.insert(lines, md_line)
        end
    end

    -- Add body content (metadata excluded)
    for _, content_line in ipairs(note.lines) do
        table.insert(lines, content_line)
    end

    return lines
end


return M
