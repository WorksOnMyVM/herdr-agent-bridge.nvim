local T = require("tests.testlib")
local Helpers = require("tests.helpers")

T.test("Sidekick adapter marks the current window on first lazy load", function()
  Helpers.reset_modules()
  package.loaded["sidekick.cli"] = nil
  package.preload["sidekick.cli"] = function()
    return {
      render = function()
        local current = vim.api.nvim_get_current_win()
        return vim.w[current].sidekick_visit and "@current.lua" or nil
      end,
      prompt = function(callback)
        callback("Explain @current.lua")
      end,
    }
  end

  require("herdr_agent.config").setup({ context = { provider = "sidekick" } })
  vim.w[vim.api.nvim_get_current_win()].sidekick_visit = nil
  local Context = require("herdr_agent.context")
  T.eq(Context.render("{file}"), "@current.lua")

  local prompt
  Context.select_prompt(function(text)
    prompt = text
  end)
  T.eq(prompt, "Explain @current.lua")

  package.preload["sidekick.cli"] = nil
  package.loaded["sidekick.cli"] = nil
end)

T.test("auto provider falls back to builtin without Sidekick", function()
  Helpers.reset_modules()
  package.loaded["sidekick.cli"] = nil
  package.preload["sidekick.cli"] = nil
  vim.cmd.edit(vim.g.herdr_agent_test_root .. "/lua/herdr_agent/init.lua")
  vim.cmd.cd(vim.g.herdr_agent_test_root)
  require("herdr_agent.config").setup({ context = { provider = "auto" } })
  T.eq(require("herdr_agent.context").provider_name(), "builtin")
end)
