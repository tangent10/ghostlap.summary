--- Sections Genius Module
--- Parses section markers in content (e.g., ----notes----, ----themes----)
--- and builds an AST with section boundaries
---
--- DESIGN NOTE: This genius intentionally uses simple line-based pattern matching
--- rather than the full lexer/parser/token infrastructure used by the todos genius.
--- Section markers are simple enough that tokenization would be overkill - we can
--- parse them directly with string patterns. Not all geniuses need the same level
--- of parsing complexity; the architecture allows for simpler implementations when
--- the grammar is straightforward.

local Genius = require("ghostlap.radar.layouts.reckon.modules.notions.genius")

--- @class radar.genius.Section
--- @field name string Section name (e.g., "notes", "themes")
--- @field start_line integer Line number where section starts (1-indexed)
--- @field end_line integer Line number where section ends (1-indexed, inclusive)

--- @class radar.genius.SectionsGenius : radar.genius.Genius
local M = {}
M.__index = M
setmetatable(M, { __index = Genius })


--- Create new sections genius instance
--- @return radar.genius.SectionsGenius
function M.new()
    local self = setmetatable({}, M)
    -- Sections genius doesn't use lexer/parser, it's simpler
    return self
end


--- Parse content and extract sections
--- @param content string The content to parse (full text or lines joined by \n)
--- @return radar.genius.Result
function M:run(content)
    local lines = vim.split(content, "\n", { plain = true })
    local sections = {}
    local current_section = nil

    -- Pattern: at least 2 dashes on each side, one contiguous word in between
    -- Example: ----notes----, --themes--, ====config====
    local section_pattern = "^%-%-*(%w+)%-%-*$"
    local section_pattern2 = "^==*(%w+)==*$"

    for i, line in ipairs(lines) do
        local section_name = line:match(section_pattern)

        if not section_name then
            section_name = line:match(section_pattern2)
        end

        if section_name then
            -- Close previous section if it exists
            if current_section then
                current_section.end_line = i - 1
                table.insert(sections, current_section)
            end

            -- Start new section
            current_section = {
                name = section_name,
                start_line = i,
                end_line = #lines,  -- Will be updated when next section starts or at EOF
            }
        end
    end

    -- Close final section
    if current_section then
        table.insert(sections, current_section)
    end

    return {
        value = sections,
        content = content,
        tokens = {},  -- No tokens for sections genius
        errors = nil,
    }
end


--- Find section at a given line number
--- @param sections radar.genius.Section[] Array of sections from run()
--- @param line_num integer Line number to check (1-indexed)
--- @return radar.genius.Section? section The section containing this line, or nil
function M.find_section_at_line(sections, line_num)
    for _, section in ipairs(sections) do
        if line_num >= section.start_line and line_num <= section.end_line then
            return section
        end
    end
    return nil
end


return M
