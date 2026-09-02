local Config = require("herdr_agent.config")
local Util = require("herdr_agent.util")

local M = {}

local BRACKETED_PASTE_START = "\27[200~"
local BRACKETED_PASTE_END = "\27[201~"

local function executable()
  local configured = Config.get().executable
  if configured and configured ~= "" then
    return configured
  end
  local injected = vim.env.HERDR_BIN_PATH
  return injected and injected ~= "" and injected or "herdr"
end

local function inside_herdr()
  if vim.env.HERDR_ENV ~= "1" or not vim.env.HERDR_PANE_ID or vim.env.HERDR_PANE_ID == "" then
    Util.notify("Neovim is not running inside a Herdr pane", vim.log.levels.WARN)
    return false
  end
  return true
end

local function abort(callback)
  if callback then
    callback()
  end
end

local function once(callback)
  local called = false
  return function(...)
    if called then
      return
    end
    called = true
    callback(...)
  end
end

local function run(args, callback, on_error)
  local ok, err = pcall(vim.system, args, { text = true }, function(result)
    vim.schedule(function()
      local callback_ok, callback_err = xpcall(function()
        callback(result)
      end, debug.traceback)
      if not callback_ok then
        Util.notify(
          ("Handling %s %s failed: %s"):format(args[1], args[2] or "command", tostring(callback_err)),
          vim.log.levels.ERROR
        )
        abort(on_error)
      end
    end)
  end)
  if not ok then
    Util.notify(("Running %s failed: %s"):format(args[1], tostring(err)), vim.log.levels.ERROR)
    abort(on_error)
  end
end

local function decode(result, action)
  if result.code ~= 0 then
    Util.notify(("%s failed: %s"):format(action, Util.error_text(result)), vim.log.levels.ERROR)
    return nil
  end
  local value = Util.json(result.stdout)
  if not value then
    Util.notify(("%s returned invalid JSON"):format(action), vim.log.levels.ERROR)
    return nil
  end
  return value
end

local function error_code(result)
  for _, text in ipairs({ result.stderr or "", result.stdout or "" }) do
    local value = Util.json(text)
    if value and type(value.error) == "table" and type(value.error.code) == "string" then
      return value.error.code
    end
  end
  return nil
end

local function agent_kind(agent)
  return agent.agent or agent.agent_kind or agent.kind
end

local function agent_state(agent)
  return agent.state or agent.status or agent.agent_status
end

local function is_blocked(agent)
  return agent.blocked_during_start == true or agent_state(agent) == "blocked"
end

local function current_pane(callback, on_error)
  run({ executable(), "pane", "current", "--current" }, function(result)
    local value = decode(result, "Reading the current Herdr pane")
    if not value then
      abort(on_error)
      return
    end

    local pane = (value.result and value.result.pane) or value.pane
    if
      type(pane) ~= "table"
      or type(pane.pane_id) ~= "string"
      or pane.pane_id == ""
      or type(pane.tab_id) ~= "string"
      or pane.tab_id == ""
      or type(pane.workspace_id) ~= "string"
      or pane.workspace_id == ""
    then
      Util.notify("Herdr did not return the current pane, tab, and workspace context", vim.log.levels.ERROR)
      abort(on_error)
      return
    end
    callback(pane)
  end, on_error)
end

local function list_agents(caller_pane, callback, on_error)
  run({ executable(), "agent", "list" }, function(result)
    local value = decode(result, "Reading Herdr agents")
    if not value then
      abort(on_error)
      return
    end

    local agents = (value.result and value.result.agents) or value.agents or {}
    if type(agents) ~= "table" then
      Util.notify("Herdr did not return an agent list", vim.log.levels.ERROR)
      abort(on_error)
      return
    end
    local wanted_kind = Config.get().agent.kind:lower()
    local matches = {}

    for _, agent in ipairs(agents) do
      if type(agent) ~= "table" then
        Util.notify("Herdr returned an invalid agent entry", vim.log.levels.ERROR)
        abort(on_error)
        return
      end
      local kind = agent_kind(agent)
      if
        agent.workspace_id == caller_pane.workspace_id
        and agent.tab_id == caller_pane.tab_id
        and type(agent.pane_id) == "string"
        and agent.pane_id ~= ""
        and type(kind) == "string"
        and kind:lower() == wanted_kind
      then
        matches[#matches + 1] = agent
      end
    end
    callback(matches, agents)
  end, on_error)
end

local function current_layout(caller_pane, callback, on_error)
  run({ executable(), "pane", "layout", "--pane", caller_pane.pane_id }, function(result)
    local value = decode(result, "Reading the current Herdr layout")
    if not value then
      abort(on_error)
      return
    end

    local layout = (value.result and value.result.layout) or value.layout
    if
      type(layout) ~= "table"
      or type(layout.workspace_id) ~= "string"
      or type(layout.tab_id) ~= "string"
      or type(layout.zoomed) ~= "boolean"
      or type(layout.focused_pane_id) ~= "string"
      or type(layout.panes) ~= "table"
    then
      Util.notify("Herdr did not return a complete pane layout", vim.log.levels.ERROR)
      abort(on_error)
      return
    end
    if layout.workspace_id ~= caller_pane.workspace_id or layout.tab_id ~= caller_pane.tab_id then
      Util.notify("The Herdr layout moved to another tab; retry the action", vim.log.levels.WARN)
      abort(on_error)
      return
    end
    callback(layout)
  end, on_error)
end

local function pane_in_layout(layout, pane_id)
  for _, pane in ipairs(layout.panes) do
    if type(pane) == "table" and pane.pane_id == pane_id then
      return true
    end
  end
  return false
end

local function revalidate_selected_agent(caller_pane, selected_agent, callback, on_error)
  list_agents(caller_pane, function(matches)
    local fresh_agent
    for _, agent in ipairs(matches) do
      if agent.pane_id == selected_agent.pane_id then
        fresh_agent = agent
        break
      end
    end
    if not fresh_agent then
      Util.notify("The selected Herdr agent moved or stopped; retry the action", vim.log.levels.WARN)
      abort(on_error)
      return
    end

    current_layout(caller_pane, function(layout)
      if not pane_in_layout(layout, caller_pane.pane_id) or not pane_in_layout(layout, fresh_agent.pane_id) then
        Util.notify("The selected Herdr agent left the current tab; retry the action", vim.log.levels.WARN)
        abort(on_error)
        return
      end
      callback(fresh_agent, layout)
    end, on_error)
  end, on_error)
end

local function set_zoom(pane_id, enabled, action, callback, on_error)
  run({ executable(), "pane", "zoom", "--pane", pane_id, enabled and "--on" or "--off" }, function(result)
    local value = decode(result, action)
    if not value then
      abort(on_error)
      return
    end

    local zoom = (value.result and value.result.zoom) or value.zoom
    if
      type(zoom) ~= "table"
      or zoom.pane_id ~= pane_id
      or zoom.focused_pane_id ~= pane_id
      or zoom.zoomed ~= enabled
    then
      Util.notify(("%s returned an unexpected zoom state"):format(action), vim.log.levels.ERROR)
      abort(on_error)
      return
    end
    if callback then
      callback(zoom)
    end
  end, on_error)
end

local function show_agent(agent, callback, on_error)
  set_zoom(agent.pane_id, false, "Showing the agent pane", callback, on_error)
end

local function choose_agent(agents, callback)
  if #agents == 0 then
    callback(nil)
    return
  end
  if #agents == 1 then
    callback(agents[1])
    return
  end

  vim.ui.select(agents, {
    prompt = ("Select a %s agent in this tab:"):format(Config.get().agent.kind),
    format_item = function(agent)
      local name = agent.name or agent.agent or Config.get().agent.kind
      return ("%s · %s · %s"):format(name, agent_state(agent) or "unknown", agent.pane_id)
    end,
  }, callback)
end

local function default_agent_name(workspace_id, tab_id)
  local scope = (tab_id or workspace_id or "tab"):lower():gsub("[^a-z0-9_-]", "_")
  local name = ("nvim_%s"):format(scope)
  if #name <= 32 then
    return name
  end

  local hash = 5381
  for index = 1, #scope do
    hash = (hash * 33 + scope:byte(index)) % 4294967296
  end
  return ("nvim_%s_%08x"):format(scope:sub(1, 18), hash)
end

local function agent_name(workspace_id, tab_id)
  local configured = Config.get().agent.name
  local name
  if type(configured) == "function" then
    local ok, value = pcall(configured, workspace_id, tab_id)
    if not ok then
      Util.notify("Resolving agent.name failed: " .. tostring(value), vim.log.levels.ERROR)
      return nil
    end
    name = value
  else
    name = configured or default_agent_name(workspace_id, tab_id)
  end

  if not Util.valid_agent_name(name) then
    Util.notify("agent.name must match [a-z][a-z0-9_-]{0,31}", vim.log.levels.ERROR)
    return nil
  end
  return name
end

local function available_default_name(name, agents)
  local used = {}
  for _, agent in ipairs(agents) do
    if type(agent.name) == "string" then
      used[agent.name] = true
    end
  end
  if not used[name] then
    return name
  end

  for index = 2, #agents + 2 do
    local suffix = "_" .. index
    local candidate = name:sub(1, 32 - #suffix) .. suffix
    if not used[candidate] then
      return candidate
    end
  end
end

local function start_agent(caller_pane, agents, callback, on_error)
  local pane_config = Config.get().pane
  local source_ratio = 1 - pane_config.size
  local name = agent_name(caller_pane.workspace_id, caller_pane.tab_id)
  if not name then
    abort(on_error)
    return
  end

  if Config.get().agent.name == nil then
    name = available_default_name(name, agents)
  else
    for _, agent in ipairs(agents) do
      if agent.name == name then
        Util.notify(
          ("Agent name '%s' is already used globally by pane %s (workspace %s, tab %s)"):format(
            name,
            agent.pane_id or "unknown",
            agent.workspace_id or "unknown",
            agent.tab_id or "unknown"
          ),
          vim.log.levels.ERROR
        )
        abort(on_error)
        return
      end
    end
  end

  set_zoom(caller_pane.pane_id, false, "Restoring the Herdr layout", function()
    run({
      executable(),
      "pane",
      "split",
      "--pane",
      caller_pane.pane_id,
      "--direction",
      pane_config.direction,
      "--ratio",
      ("%.2f"):format(source_ratio),
      "--cwd",
      vim.fn.getcwd(),
      "--no-focus",
    }, function(split_result)
      local value = decode(split_result, "Creating the agent pane")
      if not value then
        abort(on_error)
        return
      end

      local created = value.result and value.result.pane
      local pane_id = created and created.pane_id
      if not pane_id then
        Util.notify("Herdr did not return a pane ID", vim.log.levels.ERROR)
        abort(on_error)
        return
      end

      run({
        executable(),
        "agent",
        "start",
        name,
        "--kind",
        Config.get().agent.kind,
        "--pane",
        pane_id,
      }, function(start_result)
        if start_result.code ~= 0 then
          if error_code(start_result) == "agent_not_ready" then
            Util.notify("The agent is waiting for input in the new pane", vim.log.levels.WARN)
            callback({
              agent = Config.get().agent.kind,
              name = name,
              pane_id = pane_id,
              state = "blocked",
              blocked_during_start = true,
            })
            return
          end
          Util.notify(("Starting the agent failed: %s"):format(Util.error_text(start_result)), vim.log.levels.ERROR)
          abort(on_error)
          return
        end
        callback({ agent = Config.get().agent.kind, name = name, pane_id = pane_id })
      end, on_error)
    end, on_error)
  end, on_error)
end

local function same_scope(left, right)
  return left.workspace_id == right.workspace_id and left.tab_id == right.tab_id
end

local function with_agent(callback, on_error)
  if not inside_herdr() then
    abort(on_error)
    return
  end
  current_pane(function(pane)
    list_agents(pane, function(matches, agents)
      choose_agent(matches, function(agent)
        if not agent and #matches > 0 then
          abort(on_error)
          return
        end

        current_pane(function(live_pane)
          if not same_scope(pane, live_pane) then
            Util.notify("The Herdr caller moved to another tab; retry the action", vim.log.levels.WARN)
            abort(on_error)
            return
          end

          if agent then
            if #matches == 1 then
              callback(agent)
              return
            end
            revalidate_selected_agent(live_pane, agent, callback, on_error)
          else
            start_agent(live_pane, agents, callback, on_error)
          end
        end, on_error)
      end)
    end, on_error)
  end, on_error)
end

local operation_queue = {}
local operation_running = false

local function run_next_operation()
  if operation_running then
    return
  end

  local operation = table.remove(operation_queue, 1)
  if not operation then
    return
  end

  operation_running = true
  local done = once(function()
    operation_running = false
    vim.schedule(run_next_operation)
  end)
  local ok, err = xpcall(function()
    operation(done)
  end, debug.traceback)
  if not ok then
    Util.notify("Herdr operation failed: " .. tostring(err), vim.log.levels.ERROR)
    done()
  end
end

local function enqueue_operation(operation)
  operation_queue[#operation_queue + 1] = operation
  run_next_operation()
end

local function toggle_operation(done)
  if not inside_herdr() then
    done()
    return
  end

  current_pane(function(pane)
    list_agents(pane, function(matches, agents)
      current_pane(function(live_pane)
        if not same_scope(pane, live_pane) then
          Util.notify("The Herdr caller moved to another tab; retry the action", vim.log.levels.WARN)
          done()
          return
        end

        if #matches == 0 then
          start_agent(live_pane, agents, function(agent)
            show_agent(agent, done, done)
          end, done)
          return
        end

        current_layout(live_pane, function(layout)
          if not pane_in_layout(layout, live_pane.pane_id) then
            Util.notify(
              "The Neovim pane is no longer in the current Herdr layout; retry the action",
              vim.log.levels.WARN
            )
            done()
            return
          end

          local layout_agents = {}
          for _, agent in ipairs(matches) do
            if pane_in_layout(layout, agent.pane_id) then
              layout_agents[#layout_agents + 1] = agent
            end
          end
          if #layout_agents == 0 then
            Util.notify("The Herdr agent pane changed; retry the action", vim.log.levels.WARN)
            done()
            return
          end

          if not layout.zoomed then
            set_zoom(live_pane.pane_id, true, "Showing the code pane", done, done)
            return
          end
          if layout.focused_pane_id ~= live_pane.pane_id then
            Util.notify("Another Herdr pane owns the zoomed view; retry the action from Neovim", vim.log.levels.WARN)
            done()
            return
          end

          choose_agent(layout_agents, function(agent)
            if not agent then
              done()
              return
            end
            if #layout_agents == 1 then
              show_agent(agent, done, done)
              return
            end

            current_pane(function(selected_pane)
              if not same_scope(live_pane, selected_pane) then
                Util.notify("The Herdr caller moved to another tab; retry the action", vim.log.levels.WARN)
                done()
                return
              end
              revalidate_selected_agent(selected_pane, agent, function(fresh_agent, selected_layout)
                if not selected_layout.zoomed or selected_layout.focused_pane_id ~= selected_pane.pane_id then
                  Util.notify("The Herdr view changed while selecting an agent; retry the action", vim.log.levels.WARN)
                  done()
                  return
                end
                show_agent(fresh_agent, done, done)
              end, done)
            end, done)
          end)
        end, done)
      end, done)
    end, done)
  end, done)
end

function M.open()
  enqueue_operation(function(done)
    with_agent(function(agent)
      show_agent(agent, done, done)
    end, done)
  end)
end

function M.toggle()
  enqueue_operation(toggle_operation)
end

function M.stage(text)
  if type(text) ~= "string" or text == "" then
    return
  end
  if #text > Config.get().max_context_bytes then
    Util.notify("Context is too large; select a smaller region", vim.log.levels.WARN)
    return
  end

  text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  if text:find("[%z\1-\8\11\12\14-\31\127]") then
    Util.notify("Context contains terminal control characters and was not sent", vim.log.levels.WARN)
    return
  end

  enqueue_operation(function(done)
    with_agent(function(agent)
      if is_blocked(agent) then
        Util.notify("The agent is waiting for input; resolve it before sending context", vim.log.levels.WARN)
        show_agent(agent, done, done)
        return
      end

      local payload = BRACKETED_PASTE_START .. text .. "\n" .. BRACKETED_PASTE_END
      run({ executable(), "pane", "send-text", agent.pane_id, payload }, function(result)
        if result.code ~= 0 then
          Util.notify(("Sending context failed: %s"):format(Util.error_text(result)), vim.log.levels.ERROR)
          done()
          return
        end
        show_agent(agent, done, done)
      end, done)
    end, done)
  end)
end

return M
