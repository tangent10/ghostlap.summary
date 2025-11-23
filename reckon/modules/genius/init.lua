--- @class radar.genius.Genius
--- @field lexer radar.parsing.LexerBase
--- @field parser radar.parsing.ParserBase
local M = {}
M.__index = M

--- @alias radar.NotionUpdate fun(radar.ReckonNotion): radar.ReckonNotion

--- @class radar.genius.Result
--- @field value any
--- @field content string
--- @field tokens radar.parsing.Token[]
--- @field update? fun(radar.ReckonNotion) : radar.ReckonNotion update function to apply to original notions (replace text, apply substitutions, idk you'll figure this out)
--- @field errors? string[]


--- @param lexer radar.parsing.LexerBase
--- @param parser radar.parsing.ParserBase
--- @return radar.genius.Genius
function M.new(lexer, parser)
    local self = {}
    self.lexer = lexer
    self.parser = parser

    return setmetatable(self, M)
end


--- @param content string
--- @return radar.genius.Result
function M:run(content)
    error("base class must implement run!")
end


return M
