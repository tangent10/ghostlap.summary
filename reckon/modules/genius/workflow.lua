--- Workflow Genius Module
--- Executes sequences of genius actions with dependency passing
--- Enables complex multi-step operations like dailies initialization
---
--- A workflow is defined as a sequence of steps, where each step:
--- 1. Specifies an action to execute (genius action path)
--- 2. Declares input parameters (can reference previous step outputs)
--- 3. Produces outputs that can be consumed by subsequent steps
---
--- Example workflow structure:
--- {
---   name = "dailies.init_day",
---   steps = {
---     {action = "dailies.create_today", output_key = "today_notion"},
---     {action = "dailies.rollover_agenda", inputs = {prev_notion = "@yesterday_agenda"}, output_key = "agenda_notion"},
---     {action = "dailies.apply_notions", inputs = {notions = {"@today_notion", "@agenda_notion"}}}
---   }
--- }

local Align     = require("mystuff.align")
local Knowledge = require("ghostlap.radar.layouts.reckon.modules.notions.knowledge")
local NotionDTO = require("ghostlap.radar.layouts.reckon.modules.notions.dto")

local M = {}

--- @class radar.genius.WorkflowStep
--- @field action string The genius action path (e.g., "dailies.create_notion")
--- @field inputs? table Input parameters for the action (can use @refs to previous outputs)
--- @field output_key? string Key to store this step's output under for future steps

--- @class radar.genius.WorkflowDefinition
--- @field name string Workflow name for debugging
--- @field steps radar.genius.WorkflowStep[] Sequence of steps to execute

--- @class radar.genius.WorkflowContext
--- @field state radar.State The radar state
--- @field layout radar.ReckonLayout The reckon layout
--- @field outputs table Accumulated outputs from previous steps (may contain nil values)
--- @field output_keys_set table<string, boolean> Tracks which output keys have been set (even if to nil)
--- @field initial_inputs table Initial inputs provided to workflow
--- @field step_number integer the current step number


--- Resolve input references (@output_key) to actual values
--- @param inputs table Input specification with possible @refs
--- @param workflow_context radar.genius.WorkflowContext Workflow context with outputs and initial_inputs
--- @return table resolved Resolved inputs with actual values
local function resolve_inputs(inputs, workflow_context)
    local resolved = {}

    for key, value in pairs(inputs) do
        if type(value) == "string" and value:match("^@") then
            -- Reference to previous step output or initial input
            local ref_key = value:sub(2)  -- Remove @ prefix

            -- Check outputs first (including explicitly nil values), then initial inputs
            -- Note: Use output_keys_set to distinguish between "set to nil" vs "never set"
            if workflow_context.output_keys_set[ref_key] then
                resolved[key] = workflow_context.outputs[ref_key]  -- May be nil, that's ok
            elseif workflow_context.initial_inputs[ref_key] ~= nil then
                resolved[key] = workflow_context.initial_inputs[ref_key]
            else
                error(string.format("Workflow step references undefined output or input: %s", value))
            end
        elseif type(value) == "table" then
            -- Recursively resolve table values
            resolved[key] = resolve_inputs(value, workflow_context)
        else
            -- Direct value
            resolved[key] = value
        end
    end

    return resolved
end


--- Execute a single workflow step
--- @param step radar.genius.WorkflowStep
--- @param workflow_context radar.genius.WorkflowContext
--- @param knowledge radar.Knowledge Knowledge registry instance
--- @return any? output The step's output (if any)
local function execute_step(step, workflow_context, knowledge)
    -- Load the action
    local action_result = knowledge:get("/genius/actions/" .. step.action)
    if action_result.error then
        error(string.format("Action not found: %s\n%s", step.action, action_result.error))
    end

    local action_fn = action_result.value
    if type(action_fn) ~= "function" then
        error(string.format("Action %s is not a function (type: %s)", step.action, type(action_fn)))
    end

    -- Resolve inputs
    local resolved_inputs = {}
    if step.inputs then
        resolved_inputs = resolve_inputs(step.inputs, workflow_context)
    end

    -- Build action context by merging workflow context with step-specific inputs
    local action_context = {
        state = workflow_context.state,
        layout = workflow_context.layout,
        workflow_context = workflow_context,  -- Access to full workflow state
    }

    -- Merge resolved inputs into action context
    for k, v in pairs(resolved_inputs) do
        action_context[k] = v
    end

    -- Also include initial inputs for convenience
    for k, v in pairs(workflow_context.initial_inputs) do
        if action_context[k] == nil then
            action_context[k] = v
        end
    end

    -- Execute the action
    local ok, result = pcall(action_fn, action_context)
    if not ok then
        error(string.format("Step '%d.%s' failed: %s", workflow_context.step_number, step.action, tostring(result)))
    end

    return result
end


--- Execute a workflow
--- @param workflow radar.genius.WorkflowDefinition
--- @param context table Initial context with state, layout, and inputs
--- @return table outputs All step outputs
function M.execute(workflow, context)
    local state = context.state
    local layout = context.layout or state.layouts.reckon
    local initial_inputs = context.inputs or {}

    -- Initialize workflow context
    local workflow_context = {
        state = state,
        layout = layout,
        outputs = {},
        output_keys_set = {},  -- Track which output keys have been set (even if to nil)
        initial_inputs = initial_inputs,
        step_number = -1,
    }

    -- Load knowledge registry
    local notion_dto = NotionDTO.new(layout.state.db_file_path)
    local knowledge = Knowledge.new(notion_dto)

    -- Execute each step in sequence
    for i, step in ipairs(workflow.steps) do
        workflow_context.step_number = i
        -- Provide step index for debugging
        local step_name = string.format("%s (step %d/%d)", step.action, i, #workflow.steps)

        local ok, result = pcall(function()
            return execute_step(step, workflow_context, knowledge)
        end)

        if not ok then
            error(string.format("Workflow '%s' failed at %s:\n%s", workflow.name, step_name, tostring(result)))
        end

        -- Store output if key specified
        if step.output_key then
            workflow_context.outputs[step.output_key] = result
            workflow_context.output_keys_set[step.output_key] = true  -- Mark as set even if nil
        end
    end

    return workflow_context.outputs
end


--- Load a workflow definition from knowledge registry
--- @param workflow_path string Path to workflow notion (e.g., "/genius/workflows/dailies.init_day")
--- @param notion_dto radar.ReckonNotionDTO
--- @return radar.genius.WorkflowDefinition? workflow
--- @return string? error
function M.load_workflow(workflow_path, notion_dto)
    local knowledge = Knowledge.new(notion_dto)
    local result = knowledge:get(workflow_path)

    if result.error then
        return nil, string.format("Failed to load workflow %s: %s", workflow_path, result.error)
    end

    local workflow = result.value
    if type(workflow) ~= "table" or not workflow.steps then
        return nil, string.format("Invalid workflow definition at %s (must be table with 'steps' field)", workflow_path)
    end

    return workflow, nil
end


--- Execute a workflow by path
--- @param workflow_path string Path to workflow notion
--- @param context table Context with state, layout, and inputs
--- @return table outputs All step outputs
function M.execute_by_path(workflow_path, context)
    local state = context.state
    local layout = context.layout or state.layouts.reckon
    local notion_dto = NotionDTO.new(layout.state.db_file_path)

    local workflow, err = M.load_workflow(workflow_path, notion_dto)
    if err then
        error(err)
    end
    assert(workflow, "genius.workflow:execute_by_path -> workflow nil but no error!")

    return M.execute(workflow, context)
end


--- Describe a workflow's structure and requirements
--- Useful for understanding what inputs a workflow expects without peeking the notion
--- @param workflow_path string Path to workflow notion (e.g., "/genius/workflows/devlog.init_day")
--- @param notion_dto? radar.ReckonNotionDTO Optional DTO (creates one if not provided)
--- @return string description Human-readable workflow description
function M.describe(workflow_path, notion_dto)
    -- Create DTO if not provided
    if not notion_dto then
        local state = require("ghostlap.radar").state
        local reckon = state and state.layouts.reckon
        if not reckon then
            return "Error: No reckon layout available and no notion_dto provided"
        end
        notion_dto = NotionDTO.new(reckon.state.db_file_path)
    end

    -- Load workflow
    local workflow, err = M.load_workflow(workflow_path, notion_dto)
    if err then
        return string.format("Error loading workflow: %s", err)
    end
    assert(workflow, string.format("workflow nil for path: %s", workflow_path))

    -- Collect all @refs used in step inputs
    local all_refs = {}
    for _, step in ipairs(workflow.steps) do
        if step.inputs then
            for _, value in pairs(step.inputs) do
                if type(value) == "string" and value:match("^@") then
                    local ref_key = value:sub(2)
                    all_refs[ref_key] = true
                end
            end
        end
    end

    -- Collect outputs from output_key fields
    local step_outputs = {}
    local outputs = {}
    for _, step in ipairs(workflow.steps) do
        if step.output_key then
            step_outputs[step.output_key] = true
            table.insert(outputs, step.output_key)
        end
    end

    -- Distinguish initial inputs (not produced by any step) from intermediate refs
    local initial_inputs = {}
    for ref_key in pairs(all_refs) do
        if not step_outputs[ref_key] then
            table.insert(initial_inputs, ref_key)
        end
    end
    table.sort(initial_inputs)

    -- Build description
    local lines = {}
    table.insert(lines, string.format("Workflow: %s", workflow.name))
    table.insert(lines, string.format("Path: %s", workflow_path))
    table.insert(lines, "")

    -- Initial inputs section (what you need to provide when calling workflow)
    table.insert(lines, "Initial Inputs (context.inputs):")
    if #initial_inputs > 0 then
        for _, key in ipairs(initial_inputs) do
            table.insert(lines, string.format("  - %s", key))
        end
    else
        table.insert(lines, "  (none)")
    end
    table.insert(lines, "")

    -- Steps section
    table.insert(lines, "Steps:")
    local step_lines = {}
    for i, step in ipairs(workflow.steps) do
        local step_desc = string.format("  %d. %s", i, step.action)
        if step.output_key then
            step_desc = step_desc .. string.format(" → %s", step.output_key)
        end
        table.insert(step_lines, step_desc)
    end
    step_lines = Align.align_lines(step_lines, 3)
    for _, sl in ipairs(step_lines) do
        table.insert(lines, sl)
    end
    table.insert(lines, "")

    -- Outputs section
    table.insert(lines, "Outputs:")
    if #outputs > 0 then
        table.insert(lines, "  " .. table.concat(outputs, ", "))
    else
        table.insert(lines, "  (none)")
    end

    return table.concat(lines, "\n")
end


return M
