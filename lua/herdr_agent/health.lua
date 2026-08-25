local Config = require("herdr_agent.config")
local Context = require("herdr_agent.context")

local M = {}

function M.check()
  vim.health.start("herdr-agent-bridge")

  local executable = Config.get().executable or vim.env.HERDR_BIN_PATH or "herdr"
  if vim.fn.executable(executable) == 1 then
    vim.health.ok(("Herdr executable found: %s"):format(executable))
  else
    vim.health.error(("Herdr executable is not available: %s"):format(executable))
  end

  if vim.env.HERDR_ENV == "1" and vim.env.HERDR_PANE_ID and vim.env.HERDR_PANE_ID ~= "" then
    vim.health.ok(("Inherited Herdr caller context for pane %s"):format(vim.env.HERDR_PANE_ID))
    if vim.env.HERDR_WORKSPACE_ID and vim.env.HERDR_WORKSPACE_ID ~= "" then
      vim.health.info(
        ("Launch-time workspace: %s; actions resolve the live tab and workspace"):format(vim.env.HERDR_WORKSPACE_ID)
      )
    end
  else
    vim.health.warn("This Neovim instance is not running inside a Herdr pane")
  end

  local provider = Context.provider_name()
  if provider then
    vim.health.ok("Context provider: " .. provider)
  else
    vim.health.error("No context provider is available")
  end
end

return M
