--- Ids operation: Extract notion IDs from List<Notion>
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.ids'

local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

local M = {}

--- Extract IDs from List<Notion>
--- Requires List<Notion> shape
--- @param mind Mind
--- @return Mind Mind with attention=number[], shape=List<Number>
function M.ids(mind)
    -- Check shape
    if not mind.shape:matches("List<Notion>") then
        local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
        return Mind.error(string.format(
            "Ids requires List<Notion>, got: %s",
            mind.shape.str
        ))
    end

    local notions = mind.attention
    local ids = {}

    for _, notion in ipairs(notions) do
        table.insert(ids, notion.notion_id)
    end

    local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
    return Mind.of(ids, Shape.parse("List<Number>"))
        :_copy_context(mind)
end

return M
