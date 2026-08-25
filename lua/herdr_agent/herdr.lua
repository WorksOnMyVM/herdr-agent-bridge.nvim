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

local function run(args, callback)
  local ok, err = pcall(vim.system, args, { text = true }, function(result)
    vim.schedule(function()
      callback(result)
    end)
  end)
  if not ok then
    Util.notify(("Running %s failed: %s"):format(args[1], tostring(err)), vim.log.levels.ERROR)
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

local function current_pane(callback)
  run({ executable(), "pane", "current", "--current" }, function(result)
    local value = decode(result, "Reading the current Herdr pane")
    if not value then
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
      return
    end
    callback(pane)
  end)
end

local function list_agents(caller_pane, callback)
  run({ executable(), "agent", "list" }, function(result)
    local value = decode(result, "Reading Herdr agents")
    if not value then
      return
    end

    local agents = (value.result and value.result.agents) or value.agents or {}
    local wanted_kind = Config.get().agent.kind:lower()
    local matches = {}

    for _, agent in ipairs(agents) do
      local kind = agent_kind(agent)
      if
        agent.workspace_id == caller_pane.workspace_id
        and agent.tab_id == caller_pane.tab_id
        and agent.pane_id
        and type(kind) == "string"
        and kind:lower() == wanted_kind
      then
        matches[#matches + 1] = agent
      end
    end
    callback(matches, agents)
  end)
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

local function start_agent(caller_pane, agents, callback)
  local pane_config = Config.get().pane
  local source_ratio = 1 - pane_config.size
  local name = agent_name(caller_pane.workspace_id, caller_pane.tab_id)
  if not name then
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
        return
      end
    end
  end

  run({
    executable(),
    "pane",
    "split",
    "--current",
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
      return
    end

    local created = value.result and value.result.pane
    local pane_id = created and created.pane_id
    if not pane_id then
      Util.notify("Herdr did not return a pane ID", vim.log.levels.ERROR)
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
        return
      end
      callback({ agent = Config.get().agent.kind, name = name, pane_id = pane_id })
    end)
  end)
end

local function same_scope(left, right)
  return left.workspace_id == right.workspace_id and left.tab_id == right.tab_id
end

local function with_agent(callback)
  if not inside_herdr() then
    return
  end
  current_pane(function(pane)
    list_agents(pane, function(matches, agents)
      choose_agent(matches, function(agent)
        if not agent and #matches > 0 then
          return
        end

        current_pane(function(live_pane)
          if not same_scope(pane, live_pane) then
            Util.notify("The Herdr caller moved to another tab; retry the action", vim.log.levels.WARN)
            return
          end

          if agent then
            callback(agent)
          else
            start_agent(live_pane, agents, callback)
          end
        end)
      end)
    end)
  end)
end

local function focus(agent)
  run({ executable(), "agent", "focus", agent.pane_id }, function(result)
    if result.code ~= 0 then
      Util.notify(("Focusing the agent failed: %s"):format(Util.error_text(result)), vim.log.levels.ERROR)
    end
  end)
end

function M.open()
  with_agent(focus)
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

  with_agent(function(agent)
    if is_blocked(agent) then
      Util.notify("The agent is waiting for input; resolve it before sending context", vim.log.levels.WARN)
      focus(agent)
      return
    end

    local payload = BRACKETED_PASTE_START .. text .. "\n" .. BRACKETED_PASTE_END
    run({ executable(), "pane", "send-text", agent.pane_id, payload }, function(result)
      if result.code ~= 0 then
        Util.notify(("Sending context failed: %s"):format(Util.error_text(result)), vim.log.levels.ERROR)
        return
      end
      focus(agent)
    end)
  end)
end

return M
