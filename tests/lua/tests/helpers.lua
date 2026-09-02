local M = {}

function M.reset_modules()
  for name in pairs(package.loaded) do
    if name == "herdr_agent" or name:match("^herdr_agent%.") then
      package.loaded[name] = nil
    end
  end
end

function M.with_fake_system(responses, callback)
  local original = vim.system
  local calls = {}
  vim.system = function(args, _, done)
    calls[#calls + 1] = args
    local response = assert(table.remove(responses, 1), "missing fake system response")
    done(response)
    return {}
  end

  local ok, err = xpcall(function()
    callback(calls)
  end, debug.traceback)
  vim.system = original
  if not ok then
    error(err, 0)
  end
end

function M.with_notifications(callback)
  local original = vim.notify
  local notifications = {}
  vim.notify = function(message, level, opts)
    notifications[#notifications + 1] = { message = message, level = level, opts = opts }
  end

  local ok, err = xpcall(function()
    callback(notifications)
  end, debug.traceback)
  vim.notify = original
  if not ok then
    error(err, 0)
  end
end

function M.with_fake_select(callback)
  local original = vim.ui.select
  local pending
  vim.ui.select = function(items, opts, done)
    pending = { items = items, opts = opts, done = done }
  end

  local select = {}
  function select.pending()
    return pending ~= nil
  end
  function select.choose(index)
    local current = assert(pending, "no pending vim.ui.select")
    pending = nil
    current.done(current.items[index], index)
  end

  local ok, err = xpcall(function()
    callback(select)
  end, debug.traceback)
  vim.ui.select = original
  if not ok then
    error(err, 0)
  end
end

function M.herdr_env()
  vim.env.HERDR_ENV = "1"
  vim.env.HERDR_WORKSPACE_ID = "w1"
  vim.env.HERDR_PANE_ID = "w1:p1"
  vim.env.HERDR_BIN_PATH = "herdr"
end

function M.current_pane_response(workspace_id, pane_id, tab_id)
  workspace_id = workspace_id or "w1"
  pane_id = pane_id or (workspace_id .. ":p1")
  tab_id = tab_id or (workspace_id .. ":t1")
  return {
    code = 0,
    stdout = vim.json.encode({
      result = { pane = { pane_id = pane_id, tab_id = tab_id, workspace_id = workspace_id } },
    }),
    stderr = "",
  }
end

local function layout_snapshot(zoomed, opts)
  opts = opts or {}
  local workspace_id = opts.workspace_id or "w1"
  local tab_id = opts.tab_id or (workspace_id .. ":t1")
  local caller_pane_id = opts.caller_pane_id or (workspace_id .. ":p1")
  local agent_pane_ids = opts.agent_pane_ids
  if agent_pane_ids == nil then
    local agent_pane_id = opts.agent_pane_id
    if agent_pane_id == nil and opts.default_agent ~= false then
      agent_pane_id = workspace_id .. ":p2"
    end
    agent_pane_ids = agent_pane_id and { agent_pane_id } or {}
  end
  local focused_pane_id = opts.focused_pane_id or caller_pane_id
  local has_agents = #agent_pane_ids > 0
  local caller_rect = { x = 0, y = 0, width = has_agents and 84 or 120, height = 40 }
  local panes = {
    { pane_id = caller_pane_id, focused = focused_pane_id == caller_pane_id, rect = caller_rect },
  }
  local splits = {}
  for index, agent_pane_id in ipairs(agent_pane_ids) do
    local width = math.floor(36 / #agent_pane_ids)
    panes[#panes + 1] = {
      pane_id = agent_pane_id,
      focused = focused_pane_id == agent_pane_id,
      rect = { x = 84 + ((index - 1) * width), y = 0, width = width, height = 40 },
    }
    splits[index] = {
      id = "split-" .. index,
      direction = "right",
      ratio = 0.70,
      rect = { x = 0, y = 0, width = 120, height = 40 },
    }
  end
  return {
    workspace_id = workspace_id,
    tab_id = tab_id,
    zoomed = zoomed,
    area = { x = 0, y = 0, width = 120, height = 40 },
    focused_pane_id = focused_pane_id,
    panes = panes,
    splits = splits,
  }
end

function M.layout_response(zoomed, opts)
  return {
    code = 0,
    stdout = vim.json.encode({
      result = {
        layout = layout_snapshot(zoomed, opts),
      },
    }),
    stderr = "",
  }
end

function M.zoom_response(zoomed, pane_id, opts)
  opts = vim.tbl_extend("force", {}, opts or {})
  local workspace_id = opts.workspace_id or "w1"
  local caller_pane_id = opts.caller_pane_id or (workspace_id .. ":p1")
  opts.focused_pane_id = pane_id
  if opts.agent_pane_id == nil and opts.agent_pane_ids == nil and pane_id ~= caller_pane_id then
    opts.agent_pane_id = pane_id
  end
  return {
    code = 0,
    stdout = vim.json.encode({
      result = {
        zoom = {
          changed = true,
          zoom_changed = true,
          focus_changed = pane_id ~= caller_pane_id,
          pane_id = pane_id,
          focused_pane_id = pane_id,
          zoomed = zoomed,
          layout = layout_snapshot(zoomed, opts),
        },
      },
    }),
    stderr = "",
  }
end

return M
