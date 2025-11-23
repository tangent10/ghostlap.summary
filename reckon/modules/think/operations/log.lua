--- Log operation: Side-effect logging with Mind-aware formatting
--- @module 'ghostlap.radar.layouts.reckon.modules.think.operations.log'


local M = {}


--- @alias reckon.PipelineEventName
--- | "flush"


--- @class LogOp.Opts
--- @field log_level? vim.log.levels log level
--- @field print? boolean if true, print using vim.notify
--- @field notify? mind.Notification event to add to mind.meta.event queue


--- Log a message during pipeline execution
--- Always adds message to Mind.messages, optionally outputs to vim
--- @param mind Mind
--- @param message string|function String literal or function(mind) -> string
--- @param opts? {print?: boolean, log_level: vim.log.levels, notify: boolean?}
--- @return Mind Returns same Mind for chaining
function M.log(mind, message, opts)
    opts = opts or {}
    -- Resolve message (string or function)
    local resolved_message
    if type(message) == "function" then
        -- Call function with Mind to get string
        local success, result = pcall(message, mind)
        if not success then
            resolved_message = string.format("Log function failed: %s", result)
        else
            resolved_message = tostring(result)
        end
    else
        resolved_message = tostring(message)
    end

    -- Add to Mind's message accumulator (always happens)
    table.insert(mind.messages, resolved_message)

    if opts.print then
        local level = opts.log_level or vim.log.level.INFO
        vim.notify(resolved_message, level)
    end

    if opts.notify then
        -- need methods/patterns for the event queue specifically
        -- and actually [2025-11-13 Thu 22:33:34] there's a couple of patterns emerging here

        if not mind.meta.float_msg then
            mind.meta.float_msg = {}
        end
        table.insert(mind.meta.float_msg, resolved_message)

        -- set up event
        local event_key = "!notify"
        --- @type mind.Notification
        local notification = {
            on = "flush",
            key = event_key,
            -- i think, in theory, this entire callback would just be encapsulated by either
            -- well at first maybe we just define a function and apply dont-be-stupid/know-your-tools
            -- and every !notify event points to this function
            -- or you could just simplify and in the event handling code, you assign that function
            -- to, yeah okay this is simpler, if you use a keyed event, it comes with a default callback implementation
            -- i think?
            callback = function(m)
                local Window = require("ghostlap.radar.ui.window")
                vim.schedule(function() Window.info_float{
                        content = m.meta.float_msg
                    }
                end)
            end
        }

        if not mind.meta.events then
            mind.meta.events = {}
        end
        if not mind.meta.events[event_key] then
            mind.meta.events[event_key] = notification
        end
        -- table.insert(mind.meta.events, notification)
    end

    return mind
end

return M
