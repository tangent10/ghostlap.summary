--- Context metadata handling for genius actions
--- Allows actions to declare keymaps and other context-specific behavior
--- that should be applied when their output is displayed
local M = {}

--- Apply context metadata returned by a genius action
--- @param state radar.State
--- @param page radar.Page
--- @param context_meta table Context metadata with optional fields: keymaps, filetype, etc
function M.apply_context_metadata(state, page, context_meta)
    if not context_meta then return end

    -- Apply keymaps if provided
    if context_meta.keymaps then
        for _, km in ipairs(context_meta.keymaps) do
            M.apply_keymap(state, page, km)
        end
    end

    -- Apply filetype if provided
    if context_meta.filetype and page.bufnr then
        vim.api.nvim_set_option_value("filetype", context_meta.filetype, {buf = page.bufnr})
    end
end

--- Apply a single keymap from context metadata
--- @param state radar.State
--- @param page radar.Page
--- @param km table Keymap definition with fields: key, mode, action, inputs
function M.apply_keymap(state, page, km)
    if not km.key or not page.bufnr then return end

    local mode = km.mode or "n"
    local handler

    if km.action then
        -- Load the genius action and create a wrapper
        handler = function()
            local Knowledge = require("ghostlap.radar.layouts.reckon.modules.notions.knowledge")
            local NotionDTO = require("ghostlap.radar.layouts.reckon.modules.notions.dto")

            -- Load the action
            local layout = state.layouts.reckon
            local notion_dto = NotionDTO.new(layout.state.db_file_path)
            local knowledge = Knowledge.new(notion_dto)
            local action_result = knowledge:get("/genius/actions/" .. km.action)

            if action_result.error then
                vim.notify(
                    string.format("Context keymap action not found: %s\n%s", km.action, action_result.error),
                    vim.log.levels.ERROR
                )
                return
            end

            local action_fn = action_result.value
            if type(action_fn) ~= "function" then
                vim.notify(
                    string.format("Context keymap action %s is not a function", km.action),
                    vim.log.levels.ERROR
                )
                return
            end

            -- Build inputs for the action
            local inputs = {}
            if km.inputs and type(km.inputs) == "function" then
                inputs = km.inputs({state = state, page = page})
            end

            -- Build context and execute action
            local context = {
                state = state,
                page = page,
            }
            -- Merge in inputs
            for k, v in pairs(inputs) do
                context[k] = v
            end

            local ok, err = pcall(action_fn, context)
            if not ok then
                vim.notify(
                    string.format("Context keymap action %s failed: %s", km.action, tostring(err)),
                    vim.log.levels.ERROR
                )
            end
        end
    elseif km.fn and type(km.fn) == "function" then
        -- Direct function provided
        handler = km.fn
    else
        vim.notify("Keymap must have either 'action' or 'fn' field", vim.log.levels.WARN)
        return
    end

    -- Register the keymap
    vim.keymap.set(mode, km.key, handler, {
        buffer = page.bufnr,
        noremap = true,
        silent = true,
        desc = km.desc or ("genius context: " .. (km.action or "custom"))
    })
end

return M
