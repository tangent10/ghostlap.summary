local PATTERNS = require("ghostlap.radar.layouts.reckon.modules.utils").PATTERNS
local LexerBase = require("ghostlap.radar.layouts.reckon.modules.parsing.lexer_base")


--- @class radar.genius.NotionLexer : radar.parsing.LexerBase
--- @field tokens radar.genius.NotionLexerToken[]
--- @field rules table<radar.genius.NotionLexerTokenType, radar.parsing.LexerRule[]>
--- @field expecting radar.genius.NotionLexerTokenType[]
--- @field heredoc_delimiter? string Current heredoc delimiter (nil when not in heredoc)
local M = setmetatable({}, { __index = LexerBase })
M.__index = M


--- @class radar.genius.NotionLexerToken : radar.parsing.Token
--- @field token_type radar.genius.NotionLexerTokenType


--- @class radar.genius.NotionLexerRule : radar.parsing.LexerRule
--- @field expects? radar.genius.NotionLexerTokenType[]|fun(lexer: radar.genius.NotionLexer): radar.genius.NotionLexerTokenType[]?


--- @alias radar.genius.NotionLexerTokenType
--- | "TIMESTAMP_INIT"
--- | "NAME"
--- | "NOTION_ID"
--- | "KEY"
--- | "VALUE"
--- | "COLON"
--- | "STAR"
--- | "CONTENT"
--- | "OPEN_BRACE"
--- | "CLOSE_BRACE"
--- | "COMMA"
--- | "TEXT"
--- | "SPACE"
--- | "NEWLINE"
--- | "HEREDOC_START"
--- | "HEREDOC_CONTENT"
--- | "HEREDOC_END"
--- | "EOF"
--- | "ANY"
--- | "UNKNOWN"


local TIMESTAMP_INIT = "TIMESTAMP_INIT"
local NAME           = "NAME"
local NOTION_ID      = "NOTION_ID"
local KEY            = "KEY"
local VALUE          = "VALUE"
local COLON          = "COLON"
local STAR           = "STAR"
local CONTENT        = "CONTENT"
local OPEN_BRACE     = "OPEN_BRACE"
local CLOSE_BRACE    = "CLOSE_BRACE"
local COMMA          = "COMMA"
local TEXT           = "TEXT"
local SPACE          = "SPACE"
local NEWLINE        = "NEWLINE"
local HEREDOC_START  = "HEREDOC_START"
local HEREDOC_CONTENT = "HEREDOC_CONTENT"
local HEREDOC_END    = "HEREDOC_END"
local EOF            = "EOF"
local ANY            = "ANY"
local UNKNOWN        = "UNKNOWN"


-- Pre-defined static expectation arrays (allocated once at module load)
-- These never change, so we can reuse them instead of creating new arrays
local EXPECT_NEWLINE = {NEWLINE}
local EXPECT_SPACE_VALUE = {SPACE, VALUE}
local EXPECT_SPACE_KEY = {SPACE, KEY}
local EXPECT_NEWLINE_SPACE_KEY = {NEWLINE, SPACE, KEY}
local EXPECT_COLON_STAR_NEWLINE_SPACE_CLOSE = {COLON, STAR, NEWLINE, SPACE, CLOSE_BRACE}
local EXPECT_NEWLINE_SPACE_STAR_CLOSE = {NEWLINE, SPACE, STAR, CLOSE_BRACE}
local EXPECT_NEWLINE_TIMESTAMP_OPEN_CONTENT_SPACE = {NEWLINE, TIMESTAMP_INIT, OPEN_BRACE, HEREDOC_START, CONTENT, SPACE}
local EXPECT_NEWLINE_TIMESTAMP_CONTENT_SPACE = {NEWLINE, TIMESTAMP_INIT, HEREDOC_START, CONTENT, SPACE}
local EXPECT_HEREDOC_CONTENT_END = {HEREDOC_CONTENT, HEREDOC_END}


-- For NEWLINE's dynamic expectations
local EXPECT_NOTION_CONTINUE = {NEWLINE, NAME, NOTION_ID, OPEN_BRACE, HEREDOC_START, CONTENT, SPACE}
local EXPECT_METADATA_CONTINUE = {SPACE, NEWLINE, KEY, CLOSE_BRACE}


--- @type table<string, radar.genius.NotionLexerTokenType>
M.TOKEN_TYPES = {
    TIMESTAMP_INIT = TIMESTAMP_INIT,
    NAME           = NAME,
    NOTION_ID      = NOTION_ID,
    KEY            = KEY,
    VALUE          = VALUE,
    COLON          = COLON,
    STAR           = STAR,
    CONTENT        = CONTENT,
    OPEN_BRACE     = OPEN_BRACE,
    CLOSE_BRACE    = CLOSE_BRACE,
    COMMA          = COMMA,
    TEXT           = TEXT,
    SPACE          = SPACE,
    NEWLINE        = NEWLINE,
    HEREDOC_START  = HEREDOC_START,
    HEREDOC_CONTENT = HEREDOC_CONTENT,
    HEREDOC_END    = HEREDOC_END,
    EOF            = EOF,
    ANY            = ANY,
    UNKNOWN        = UNKNOWN,
}


-- Table-driven lexer rules
-- Order matters: more specific patterns should come before general ones
--- @type table<radar.genius.NotionLexerTokenType, radar.genius.NotionLexerRule[]>
M.LEXER_RULES = {
    TIMESTAMP_INIT = {
        {
            pattern = "^%s*" .. PATTERNS.TIMESTAMP,
            token_type = TIMESTAMP_INIT,
            expects = EXPECT_NEWLINE  -- Use static array
        },
    },
    NAME = {
        {
            pattern = "^%% [^\n]+",
            token_type = NAME,
            expects = EXPECT_NEWLINE  -- Use static array
        },
    },
    NOTION_ID = {
        {
            pattern = "^id#%d+",
            token_type = NOTION_ID,
            expects = EXPECT_NEWLINE  -- Use static array
        },
    },
    KEY = {
        {
            pattern = "^[^%s:\n*{}]+",
            token_type = KEY,
            expects = EXPECT_COLON_STAR_NEWLINE_SPACE_CLOSE,  -- Use static array
        },
    },
    VALUE = {
        {
            pattern = "^[^%s{}*\n][^{}*\n]*[^%s{}*\n]",
            token_type = VALUE,
            expects = EXPECT_NEWLINE_SPACE_STAR_CLOSE  -- Use static array
        },
        {
            -- single char
            pattern = "^[^%s{}*%[%]\n]",
            token_type = VALUE,
            expects = EXPECT_NEWLINE_SPACE_STAR_CLOSE  -- Use static array
        },
    },
    COLON = {
        {
            pattern = "^:",
            token_type = COLON,
            expects = EXPECT_SPACE_VALUE,  -- Use static array
        },
    },
    STAR = {
        {
            pattern = "^%*",
            token_type = STAR,
            expects = EXPECT_SPACE_KEY,  -- Use static array
        },
    },
    CONTENT = {
        {
            pattern = "^[^%s][^\n]*",
            token_type = CONTENT,
            expects = EXPECT_NEWLINE_TIMESTAMP_CONTENT_SPACE  -- No OPEN_BRACE after content starts
        },
    },
    HEREDOC_START = {
        {
            pattern = "^<<<[%w_]+",
            token_type = HEREDOC_START,
            expects = EXPECT_NEWLINE,
            --- Custom handler to capture delimiter
            --- @param lexer radar.genius.NotionLexer
            --- @param match string
            on_match = function(lexer, match)
                -- Extract delimiter from <<<DELIMITER
                local delimiter = match:match("^<<<([%w_]+)")
                lexer.heredoc_delimiter = delimiter
            end
        },
    },
    HEREDOC_CONTENT = {
        {
            -- Match any line that is NOT the heredoc end delimiter
            pattern = function(lexer)
                if not lexer.heredoc_delimiter then return nil end
                -- Match entire line if it doesn't start with delimiter
                return "^[^\n]*"
            end,
            token_type = HEREDOC_CONTENT,
            expects = EXPECT_NEWLINE,
            --- Check if this line is actually the delimiter
            --- @param lexer radar.genius.NotionLexer
            --- @param match string
            should_match = function(lexer, match)
                if not lexer.heredoc_delimiter then return false end
                -- Don't match if this line IS the delimiter
                return match ~= lexer.heredoc_delimiter
            end
        },
    },
    HEREDOC_END = {
        {
            pattern = function(lexer)
                if not lexer.heredoc_delimiter then return nil end
                -- Match the exact delimiter
                return "^" .. lexer.heredoc_delimiter
            end,
            token_type = HEREDOC_END,
            expects = EXPECT_NEWLINE_TIMESTAMP_CONTENT_SPACE,  -- No OPEN_BRACE after heredoc ends
            --- Clear delimiter state
            --- @param lexer radar.genius.NotionLexer
            on_match = function(lexer)
                lexer.heredoc_delimiter = nil
            end
        },
    },
    OPEN_BRACE = {
        {
            pattern = "^{",
            token_type = OPEN_BRACE,
            expects = EXPECT_NEWLINE_SPACE_KEY,  -- Use static array
        },
    },
    CLOSE_BRACE = {
        {
            pattern = "^}",
            token_type = CLOSE_BRACE,
            expects = EXPECT_NEWLINE_TIMESTAMP_CONTENT_SPACE,  -- No OPEN_BRACE after metadata closes
        },
    },
    SPACE = {
        {
            pattern = "^ +",
            token_type = SPACE
        },
    },
    NEWLINE = {
        {
            pattern = "^\n",
            token_type = NEWLINE,
            --- @param lexer radar.genius.NotionLexer
            expects = function(lexer)
                -- If we're in a heredoc, expect heredoc content or end
                if lexer.heredoc_delimiter then
                    return EXPECT_HEREDOC_CONTENT_END
                end

                -- Optimize by checking last token once
                local last_token = lexer.tokens[#lexer.tokens]
                if not last_token then return nil end

                local last_type = last_token.token_type

                -- Check for notion continuation contexts
                if last_type == TIMESTAMP_INIT or last_type == NAME or last_type == NOTION_ID then
                    return EXPECT_NOTION_CONTINUE  -- Use static array
                end

                -- Check for metadata continuation contexts
                if last_type == VALUE or last_type == KEY then
                    return EXPECT_METADATA_CONTINUE  -- Use static array
                end

                -- Check for space followed by VALUE or KEY
                if last_type == SPACE and #lexer.tokens >= 2 then
                    local prev_token = lexer.tokens[#lexer.tokens - 1]
                    if prev_token and (prev_token.token_type == VALUE or prev_token.token_type == KEY) then
                        return EXPECT_METADATA_CONTINUE  -- Use static array
                    end
                end
            end
        },
    },
}


-- Static expectation for initial state
local EXPECT_INITIAL = {TIMESTAMP_INIT}


-- Pre-compute rule arrays for each expectation combination
-- This runs ONCE at module load, not during lexing
local EXPECTED_RULES_CACHE = {}


local function build_expected_rules_cache()
    -- Build cache for all static expectation arrays
    local all_expectations = {
        EXPECT_INITIAL,
        EXPECT_NEWLINE,
        EXPECT_SPACE_VALUE,
        EXPECT_SPACE_KEY,
        EXPECT_NEWLINE_SPACE_KEY,
        EXPECT_COLON_STAR_NEWLINE_SPACE_CLOSE,
        EXPECT_NEWLINE_SPACE_STAR_CLOSE,
        EXPECT_NEWLINE_TIMESTAMP_OPEN_CONTENT_SPACE,
        EXPECT_NEWLINE_TIMESTAMP_CONTENT_SPACE,
        EXPECT_NOTION_CONTINUE,
        EXPECT_METADATA_CONTINUE,
        EXPECT_HEREDOC_CONTENT_END
    }

    for _, expect_array in ipairs(all_expectations) do
        local rules = {}
        for _, token_type in ipairs(expect_array) do
            local type_rules = M.LEXER_RULES[token_type]
            if type_rules then
                for _, rule in ipairs(type_rules) do
                    table.insert(rules, rule)
                end
            end
        end
        -- Use the array itself as the key (by reference)
        EXPECTED_RULES_CACHE[expect_array] = rules
    end
end


-- Build the cache after rules are defined
build_expected_rules_cache()


--- @param input string
--- @return radar.genius.NotionLexer
function M:new(input)
    local instance = LexerBase.new(self, input) --[[@as radar.genius.NotionLexer]]

    instance.rules = M.LEXER_RULES
    instance.expected_rules_cache = EXPECTED_RULES_CACHE  -- Pass the cache
    instance.heredoc_delimiter = nil  -- Initialize heredoc state
    -- could add space + newline if you want to allow leading whitespace,
    -- but i'm happy to be strict here
    instance.expecting = EXPECT_INITIAL  -- Use static array
    return instance
end


--- @param input string
--- @param opts? {on_run?: fun(lexer: radar.parsing.LexerBase): any} action to run at the start of each loop of the lexer
--- @return radar.genius.NotionLexerToken[]
function M.tokenize(input, opts)
    local lexer = M:new(input)
    return lexer:run(opts) --[[@as radar.genius.NotionLexerToken[] ]]
end


return M
