local T = require("tests.testlib")
local Helpers = require("tests.helpers")

T.test("public interface sends custom-provider context through Herdr", function()
  Helpers.reset_modules()
  Helpers.herdr_env()

  local provider = {
    name = "test",
    render = function(template)
      T.eq(template, "{file}")
      return "@custom.lua"
    end,
    select_prompt = function() end,
  }
  local Agent = require("herdr_agent").setup({ context = { provider = provider } })

  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p7","state":"idle"}]}}',
      stderr = "",
    },
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Agent.send_file()
    T.wait(function()
      return #calls == 5
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4][5], "\27[200~@custom.lua\n\27[201~")
  end)
end)

T.test("setup installs opt-in keymaps", function()
  Helpers.reset_modules()
  require("herdr_agent").setup({
    keymaps = {
      open = "<leader>aa",
      send_this = "<leader>at",
      send_file = "<leader>af",
      send_selection = "<leader>av",
      prompt = "<leader>ap",
    },
  })
  T.truthy(vim.fn.maparg("<leader>aa", "n", false, true).lhs)
  T.truthy(vim.fn.maparg("<leader>at", "x", false, true).lhs)
  T.truthy(vim.fn.maparg("<leader>av", "x", false, true).lhs)
  require("herdr_agent.keymaps")._clear()
end)

T.test("plugin file registers working user commands", function()
  Helpers.reset_modules()
  Helpers.herdr_env()
  vim.g.loaded_herdr_agent_bridge = nil
  vim.cmd.runtime("plugin/herdr-agent.lua")
  T.eq(vim.fn.exists(":HerdrAgentOpen"), 2)
  T.eq(vim.fn.exists(":HerdrAgentPrompt"), 2)
  local commands = vim.api.nvim_get_commands({})
  T.eq(commands.HerdrAgentSendThis.range, ".")
  T.eq(commands.HerdrAgentSendSelection.range, ".")
  T.eq(commands.HerdrAgentPrompt.range, ".")

  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "    alpha", "      beta" })
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.cmd("normal! vj$")
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "x", false)
  T.eq(vim.fn.mode(), "n")
  require("herdr_agent").setup({ context = { provider = "builtin" } })

  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p8","state":"idle"}]}}',
      stderr = "",
    },
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    vim.cmd("'<,'>HerdrAgentSendSelection")
    T.wait(function()
      return #calls == 5
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4][5], "\27[200~alpha\n  beta\n\27[201~")
  end)
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "x", false)
end)
