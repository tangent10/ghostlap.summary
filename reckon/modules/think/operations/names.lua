--- Names operation: Extract notion names from List<Notion>
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.names'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Extract names from List<Notion>
--- Requires List<Notion> shape
--- @param mind Mind
--- @return Mind Mind with attention=string[], shape=List<String>
function M.names(mind)
    -- Check shape
    if not mind.shape:matches("List<Notion>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "Names requires List<Notion>, got: %s",
            mind.shape.str
        ))
    end

    local notions = mind.attention
    local names = {}

    for _, notion in ipairs(notions) do
        table.insert(names, notion.name)
    end

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    return Mind.of(names, Shape.parse("List<String>"))
        :_copy_context(mind)
end

return M
