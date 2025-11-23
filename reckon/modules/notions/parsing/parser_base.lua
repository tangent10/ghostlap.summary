--- Base parser class for all reckon parsers
--- @class radar.parsing.ParserBase
--- @field tokens radar.parsing.Token[] Token array from lexer
--- @field pos integer Current position in token array
local M = {}
M.__index = M


--- Create a new parser instance
--- @param tokens radar.parsing.Token[]
--- @return radar.parsing.ParserBase
function M:new(tokens)
    local instance = setmetatable({}, self)
    instance.tokens = tokens
    instance.pos = 1
    return instance
end


--- Get current token without advancing
--- @return radar.parsing.Token?
function M:current()
    return self.tokens[self.pos]
end


--- Look ahead at token(s) without advancing
--- @param offset? integer How far to look ahead (default 1)
--- @return radar.parsing.Token?
function M:peek(offset)
    local peek_pos = self.pos + (offset or 1)
    return self.tokens[peek_pos]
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
    -- note: if you are comparing the two, this is quite different,
    --       positionally-speaking, from lexer_base:lookback. in the lexer
    --       we are building the tokens list as we go. but in the parser,
    --       we are working with the single, constant list of input lexer tokens
    local len_tokens = #self.tokens
    if len_tokens < #token_types then
        return false
    end

    for i, expected_type in ipairs(token_types) do
        if expected_type == "ANY" then
            goto continue
        end

        local token_idx = self.pos - i
        if token_idx < 1 or not self:type_token_at(expected_type, token_idx) then
            return false
        end

        ::continue::
    end
    return true
end


--- Check types of previous tokens. Use "ANY" to accept any token type at that position.
--- @param token_types string[]
--- @return boolean
function M:lookahead(token_types)
    local len_tokens = #self.tokens
    if (len_tokens + self.pos) > #token_types then
        return false
    end

    for i, expected_type in ipairs(token_types) do
        if expected_type == "ANY" then
            goto continue
        end

        local offset = i
        local next_token = self:peek(offset)
        if not next_token then
            -- should never hit this because of the first length guard i think?
            return false
        end

        ::continue::
    end
    return true
end


--- Advance to next token
--- @return radar.parsing.Token? The token we were on before advancing
function M:advance()
    local token = self:current()
    if token and token.token_type ~= "EOF" then
        self.pos = self.pos + 1
    end
    return token
end


--- Check if current token matches expected type
--- @param expected_type string
--- @return boolean
function M:match(expected_type)
    local token = self:current()
    return (token and token.token_type == expected_type) or false
end


--- Check if current token matches type (alias for match)
--- @param token_type string
--- @return boolean
function M:is_at(token_type)
    local token = self:current()
    return token ~= nil and token.token_type == token_type
end


--- Consume token if it matches type
--- @param token_type string
--- @return radar.parsing.Token?
function M:consume(token_type)
    if self:is_at(token_type) then
        return self:advance()
    end
    return nil
end


--- Check if we've reached end of tokens
--- @return boolean
function M:is_at_end()
    local token = self:current()
    return not token or token.token_type == "EOF"
end


--- Skip whitespace tokens (SPACE and NEWLINE)
function M:skip_whitespace()
    while self:is_at("SPACE") or self:is_at("NEWLINE") do
        self:advance()
    end
end


--- Skip tokens of given types
--- @param skip_types string[]
function M:skip(skip_types)
    local skip_set = {}
    for _, type in ipairs(skip_types) do
        skip_set[type] = true
    end

    while not self:is_at_end() do
        local token = self:current()
        assert(token, "token should never be nil i think -- or maybe you add a check for `if not token or ..`")
        if not skip_set[token.token_type] then
            break
        end
        self:advance()
    end
end


--- Main parsing method - subclasses must implement
--- @return any
function M:run()
    error("Subclass must implement run() method")
end


return M
