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

return M
