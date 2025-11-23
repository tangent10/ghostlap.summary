--- @class radar.parsing.LexerBase
--- @field input string Input text to tokenize
--- @field pos number Current position in input
--- @field line number Current line number
--- @field col number Current column number
--- @field tokens radar.parsing.Token[] Array of tokens
--- @field rules table<string, radar.parsing.LexerRule[]> Lexer rules for this lexer
--- @field expecting? string[] Expected token types (optional state management)
--- @field expected_rules_cache table Pre-computed cache of expected rules
local M = {}
M.__index = M


--- Create a new lexer instance
--- @param input string
--- @return radar.parsing.LexerBase
function M:new(input)
    local instance = setmetatable({}, self)
    instance.input  = input
    instance.pos    = 1
    instance.line   = 1
    instance.col    = 1
    instance.tokens = {}
    instance.rules  = {}  -- To be set by derived classes
    return instance
end


--- Look ahead at a character without advancing position
--- @param offset_start? number
--- @param offset_end? number
--- @return string?
function M:peek(offset_start, offset_end)
    local peek_pos = self.pos + (offset_start or 0)
    if peek_pos > #self.input then
        return nil
    end
    offset_end = offset_end or peek_pos
    return self.input:sub(peek_pos, offset_end)
end


--- Advance position and update line/column tracking
--- @return string?
function M:advance()
    if self.pos > #self.input then
        return nil
    end

    -- Get byte value instead of creating substring!
    local byte = self.input:byte(self.pos)
    self.pos = self.pos + 1

    if byte == 10 then  -- '\n' = 10
        self.line = self.line + 1
        self.col = 1
    else
        self.col = self.col + 1
    end

    -- Only create string when needed (return value)
    return string.char(byte)
end


--- Add a token to the tokens array
--- @param token_type string
--- @param value string
--- @param start_pos integer
--- @param start_line integer
--- @param start_col integer
function M:add_token(token_type, value, start_pos, start_line, start_col)
    table.insert(self.tokens, {
        token_type = token_type,
        value = value,
        position = start_pos,  -- byte position in source string
        line = start_line,
        column = start_col,
        idx = #self.tokens + 1,  -- index in tokens array (1-based)
    })
end


--- Check token type at specific index
--- @param token_type string
--- @param idx integer
--- @return boolean
function M:type_token_at(token_type, idx)
    return self.tokens[idx] and self.tokens[idx].token_type == token_type
end


--- Check types of previous tokens. Use "ANY" to accept any token type at that position.
--- @param token_types string[]
--- @return boolean
function M:lookback(token_types)
    local len_tokens = #self.tokens
    -- Check if we have enough tokens to look back
    if len_tokens < #token_types then
        return false
    end

    for i, expected_type in ipairs(token_types) do
        if expected_type == "ANY" then
            goto continue
        end

        local offset = i - 1
        local token_idx = len_tokens - offset
        if token_idx < 1 or not self:type_token_at(expected_type, token_idx) then
            return false
        end

        ::continue::
    end
    return true
end


--- Get rules that match currently expected tokens
--- @return radar.parsing.LexerRule[] Filtered rules matching expected tokens
function M:get_expected()
    -- Fast path: if we have a pre-computed cache, use it
    if self.expected_rules_cache then
        local cached = self.expected_rules_cache[self.expecting]
        if cached then
            return cached  -- No allocation, just return pre-built array!
        end
    end

    -- This should never happen with static expectations
    error("Expected rules not found in cache for: " .. table.concat(self.expecting or {}, ", "))
end

--- Main lexing loop
--- @param opts? {on_run?: fun(lexer: radar.parsing.LexerBase): any} action to run at the start of each loop of the lexer
--- @return radar.parsing.Token[]
function M:run(opts)
    opts = opts or {}
    -- Get initial expected rules
    local expected_rules = self:get_expected()

    while self.pos <= #self.input do
        local start_pos = self.pos
        local start_line = self.line
        local start_col = self.col
        local matched = false

        if opts.on_run then
            opts.on_run(self)
        end

        -- Try each lexer rule in order
        for _, rule in ipairs(expected_rules) do
            -- Get pattern (may be string or function)
            local pattern = rule.pattern
            if type(pattern) == "function" then
                pattern = pattern(self)
                if not pattern then
                    goto continue_rule
                end
            end

            -- Use anchored pattern matching at exact position
            local match = self.input:match(pattern, self.pos)

            if match then
                -- Check condition if it exists
                if not rule.condition or rule.condition(self) then
                    -- Check should_match if it exists
                    if rule.should_match and not rule.should_match(self, match) then
                        goto continue_rule
                    end

                    for _ = 1, #match do
                        self:advance()
                    end

                    -- Call on_match hook if it exists
                    if rule.on_match then
                        rule.on_match(self, match)
                    end

                    -- Update expectations before adding token
                    if rule.expects then
                        if type(rule.expects) == "table" then
                            --- @diagnostic disable-next-line:assign-type-mismatch
                            self.expecting = rule.expects
                            -- Update expected rules for next iteration
                            expected_rules = self:get_expected()
                        elseif type(rule.expects) == "function" then
                            local expect_result = rule.expects(self)
                            if expect_result then
                                self.expecting = expect_result
                                -- Update expected rules for next iteration
                                expected_rules = self:get_expected()
                            end
                        else
                            error("bad rule.expects: " .. vim.inspect(rule, {newline=""}))
                        end
                    end

                    self:add_token(rule.token_type, match, start_pos, start_line, start_col)
                    matched = true
                    break
                end
            end

            ::continue_rule::
        end

        -- If no rule matched, advance and add unknown token
        if not matched then
            local char = self:advance()
            if char then
                -- Cache the expecting string for performance
                local expecting_str = table.concat(self.expecting, ", ")
                self:add_token("UNKNOWN", "`" .. char .. "` ; available:{ " .. expecting_str .. " }", start_pos, start_line, start_col)
            end
        end
    end

    -- Add EOF token
    self:add_token("EOF", "", self.pos, self.line, self.col)

    return self.tokens
end


return M
