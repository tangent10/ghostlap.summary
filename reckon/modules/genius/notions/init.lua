local Genius = require("ghostlap.radar.layouts.reckon.modules.notions.genius")
local lexer  = require("ghostlap.radar.layouts.reckon.modules.notions.genius.notions.lexer")
local parser = require("ghostlap.radar.layouts.reckon.modules.notions.genius.notions.parser")
local Strings = require("ghostlap.utils.strings")


--- @class radar.genius.NotionResult : radar.genius.Result
--- @field value radar.ReckonNotion[]


--- @class radar.genius.NotionGenius : radar.genius.Genius
--- @field lexer radar.genius.NotionLexer
--- @field parser radar.notions.Parser
local M = {}
M.__index = M
setmetatable(M, { __index = Genius })


--- @return radar.genius.NotionGenius
function M.new()
    local self = Genius.new(lexer, parser)
    return setmetatable(self, M) --[[@as radar.genius.NotionGenius]]
end


--- @param tokens radar.parsing.Token[]
--- @param content string
--- @return ghostlap.StringRange[]
function M.get_metadata_removal_ranges(tokens, content)
    --- @type ghostlap.StringRange[]
    local ranges = {}
    --- @type ghostlap.StringRange?
    local current = nil

    for _, token in ipairs(tokens) do
        if token.token_type == "OPEN_BRACE" then
            if current then
                error("hit open brace before close brace! " .. vim.inspect(token))
            end
            --- @diagnostic disable-next-line: missing-fields
            current = { start_pos = token.position, replacement = "" }
        elseif token.token_type == "CLOSE_BRACE" then
            if not current then
                error("hit close brace before starting open brace! " .. vim.inspect(token))
            end
            local end_pos = token.position + #token.value - 1 -- include the closing brace

            -- Check if there's a newline immediately after the close brace
            if end_pos < #content and content:sub(end_pos + 1, end_pos + 1) == "\n" then
                end_pos = end_pos + 1 -- include the newline
            end

            current.end_pos = end_pos
            table.insert(ranges, current)
            current = nil
        end
    end

    return ranges
end


--- Remove all metadata tokens from content
--- @param content string
--- @return string
function M:remove_metadata(content)
    local tokens = self.lexer.tokenize(content)
    local removal_ranges = M.get_metadata_removal_ranges(tokens, content)

    if #removal_ranges == 0 then
        return content
    end

    return Strings.replace_ranges(content, removal_ranges)
end


--- @return radar.genius.NotionResult
function M:run(content)
    local tokens = self.lexer.tokenize(content)
    local notions, err = self.parser.parse(tokens, content)

    local result = {
        value = notions,
        content = content,
        tokens = tokens,
        errors = (err and {err})
    }

    return result
end


return M
