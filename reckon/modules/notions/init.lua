local db = require("ghostlap.radar.layouts.reckon.db")
local NotionDTO = require("ghostlap.radar.layouts.reckon.modules.notions.dto")
local parser = require("ghostlap.radar.layouts.reckon.modules.notions.genius.notions.parser")
local Notion = require("ghostlap.radar.layouts.reckon.modules.notions.notion")

local M = {}

-- Export parser submodule
M.parser = parser


-- @param page radar.ReckonNotesPage|radar.ReckonOverviewPage|radar.ReckonAgendaPage
--- Save notions to database and regenerate buffer from DB
--- @param page radar.Page
--- @param notes radar.ReckonNotion[]
--- @param notion_dto radar.ReckonNotionDTO DTO instance for database operations
function M.save_and_update_buffer(page, notes, notion_dto)
    local notion_ids = {}  -- Track all notion IDs we're working with

    -- Separate into updates (have notion_id) vs creates (no notion_id)
    local updates = {}
    local creates = {}

    for _, note in ipairs(notes) do
        if note.notion_id then
            table.insert(updates, {
                notion_id = note.notion_id,
                name = note.name,
                content = note:content(),
                props = note.props,
                metadata_style = note.metadata_style
            })
            table.insert(notion_ids, note.notion_id)
        else
            table.insert(creates, note)
        end
    end

    -- Batch update all existing notions in a single transaction
    if #updates > 0 then
        local success, err = notion_dto:batch_update(updates)
        if not success then
            vim.notify("Failed to batch update notions: " .. tostring(err), vim.log.levels.ERROR)
            return
        end
    end

    -- Create new notions individually (less common, acceptable to be slower)
    for _, note in ipairs(creates) do
        local success, notion_id = pcall(notion_dto.create, notion_dto, {
            name = note.name,
            content = note:content(),
            props = note.props,
            metadata_style = note.metadata_style,
            timestamp = note.timestamp
        })

        if success and notion_id then
            table.insert(notion_ids, notion_id)
        else
            -- Handle error (constraint violation or other database error)
            local error_msg = tostring(notion_id) or "notion_id nil"
            if error_msg:match("duplicate record") then
                vim.notify(string.format(
                    "Duplicate notion: '%s' at [%s]\n" ..
                    "Options:\n" ..
                    "1. Change the name\n" ..
                    "2. Update the timestamp\n" ..
                    "3. This will update the existing notion on next save",
                    note.name,
                    note.timestamp or "current time"
                ), vim.log.levels.WARN)
            else
                vim.notify("Failed to save notion: " .. error_msg, vim.log.levels.ERROR)
            end
            return
        end
    end

    -- Query the database for all notions we just saved
    if #notion_ids > 0 then
        local query_success, saved_notions = pcall(notion_dto.fetch_by_ids, notion_dto, notion_ids)
        if query_success then
            -- Regenerate the entire buffer from database results
            local lines = M.parser.write_notions(saved_notions)
            page:set_lines(lines)
        else
            vim.notify("Failed to query saved notions: " .. tostring(saved_notions), vim.log.levels.ERROR)
        end
    end
end


--- Display query results using Notions.parser.write_notions
--- @param page radar.ReckonNotesPage|radar.ReckonOverviewPage|radar.ReckonAgendaPage
--- @param notions radar.ReckonNotion|radar.ReckonNotion[]
function M.display_query_results(page, notions)
    if notions.name then
        -- adding [2025-10-26 Sun 13:25:41] i *think* this should be generally safe!
        notions = {notions}
    end
    local lines = M.parser.write_notions(notions)
    page:set_lines(lines)
end


-- Note: DTO methods are now instance-based. Create a NotionDTO instance with:
-- local notion_dto = NotionDTO.new(db_file_path)
-- Then call methods like: notion_dto:create(args)

M.Notion = Notion

return M
