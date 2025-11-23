--- WithNavigation Operation: Enable <CR> navigation from output table rows to notions
--- Only works when Mind has source_notion_ids in meta (from Query operation)
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.with_navigation'

local M = {}

--- Enable navigation from table output to notions
--- Sets meta.enable_navigation = true if source_notion_ids exists
--- @param mind Mind
--- @return Mind Returns self for chaining
function M.with_navigation(mind)
    -- Check if we have notion IDs to navigate to
    if not mind.meta.source_notion_ids then
        return mind:Tell("WithNavigation: no source_notion_ids in meta (use after Query)")
    end

    -- Enable navigation metadata
    return mind:WithMeta("enable_navigation", true)
end

return M
