local Config = require("herdr_agent.config")

local M = {
  name = "sidekick",
}

local cached_cli

local function mark_context_window()
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  if vim.bo[buf].filetype ~= "sidekick_terminal" then
    -- Sidekick normally writes this on WinEnter. A first lazy load happens
    -- after the current window was entered, so identify it explicitly.
    vim.w[win].sidekick_visit = vim.uv.hrtime()
  end
end

local function load_cli()
  if cached_cli then
    mark_context_window()
    return cached_cli
  end

  local ok, cli = pcall(require, "sidekick.cli")
  if not ok then
    local lazy_ok, lazy = pcall(require, "lazy")
    if lazy_ok and type(lazy.load) == "function" then
      local plugin = Config.get().context.sidekick.plugin
      pcall(lazy.load, { plugins = { plugin } })
    end
    ok, cli = pcall(require, "sidekick.cli")
  end

  if not ok then
    return nil, "Sidekick is not available"
  end
  cached_cli = cli
  mark_context_window()
  return cli
end

function M.available()
  return load_cli() ~= nil
end

function M.render(template)
  local cli, err = load_cli()
  if not cli then
    return nil, err
  end

  local ok, text = pcall(cli.render, { msg = template })
  if not ok then
    return nil, "Sidekick context rendering failed: " .. tostring(text)
  end
  if type(text) ~= "string" or text == "" then
    return nil, "Sidekick produced no context"
  end
  return text
end

function M.select_prompt(callback)
  local cli, err = load_cli()
  if not cli then
    return nil, err
  end

  local ok, prompt_err = pcall(cli.prompt, function(text)
    callback(type(text) == "string" and text ~= "" and text or nil)
  end)
  if not ok then
    return nil, "Sidekick prompt picker failed: " .. tostring(prompt_err)
  end
  return true
end

function M._reset()
  cached_cli = nil
end

return M
