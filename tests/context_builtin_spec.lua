local T = require("tests.testlib")
local Helpers = require("tests.helpers")

local function edit_fixture()
  vim.cmd.edit(vim.g.herdr_agent_test_root .. "/lua/herdr_agent/init.lua")
  vim.cmd.cd(vim.g.herdr_agent_test_root)
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
end

T.test("builtin context renders file and position", function()
  Helpers.reset_modules()
  edit_fixture()
  require("herdr_agent.config").setup({ context = { provider = "builtin" } })
  local Context = require("herdr_agent.context")
  T.eq(Context.render("{file}"), "@lua/herdr_agent/init.lua")
  T.eq(Context.render("{position}"), "@lua/herdr_agent/init.lua :L3:C1")
  T.eq(Context.render("Review {this}"), "Review @lua/herdr_agent/init.lua :L3:C1")

  vim.cmd("normal! vll")
  T.eq(Context.render("{this}"), "@lua/herdr_agent/init.lua :L3:C1-C3")
  T.eq(Context.render("{position}"), "@lua/herdr_agent/init.lua :L3:C1-C3")
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "x", false)

  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  vim.cmd("normal! Vj")
  T.eq(Context.render("{this}"), "@lua/herdr_agent/init.lua :L3-L4")
  T.eq(Context.render("{line}"), "@lua/herdr_agent/init.lua :L3-L4")
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "x", false)
end)

T.test("builtin context renders diagnostics", function()
  Helpers.reset_modules()
  edit_fixture()
  require("herdr_agent.config").setup({ context = { provider = "builtin" } })
  local namespace = vim.api.nvim_create_namespace("herdr-agent-test")
  vim.diagnostic.set(namespace, 0, {
    { lnum = 1, col = 2, severity = vim.diagnostic.severity.ERROR, message = "broken" },
  })
  local text = require("herdr_agent.context").render("{diagnostics}")
  vim.diagnostic.reset(namespace, 0)
  T.matches(text, "%[ERROR%] broken")
  T.matches(text, "@lua/herdr_agent/init%.lua :L2:C3")
end)

T.test("builtin diagnostics_all includes other buffers", function()
  Helpers.reset_modules()
  edit_fixture()
  require("herdr_agent.config").setup({ context = { provider = "builtin" } })

  local current = vim.api.nvim_get_current_buf()
  local other = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_buf_set_name(other, vim.g.herdr_agent_test_root .. "/tests/other.lua")
  local namespace = vim.api.nvim_create_namespace("herdr-agent-test-all")
  vim.diagnostic.set(namespace, current, {
    { lnum = 0, col = 0, severity = vim.diagnostic.severity.WARN, message = "current warning" },
  })
  vim.diagnostic.set(namespace, other, {
    { lnum = 2, col = 4, severity = vim.diagnostic.severity.ERROR, message = "other error" },
  })

  local text = require("herdr_agent.context").render("{diagnostics_all}")
  vim.diagnostic.reset(namespace)
  vim.api.nvim_buf_delete(other, { force = true })

  T.matches(text, "current warning")
  T.matches(text, "@lua/herdr_agent/init%.lua :L1:C1")
  T.matches(text, "other error")
  T.matches(text, "@tests/other%.lua :L3:C5")
end)

T.test("builtin context renders and dedents a visual selection", function()
  Helpers.reset_modules()
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "    alpha", "      beta" })
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  require("herdr_agent.config").setup({ context = { provider = "builtin" } })

  vim.cmd("normal! vj$")
  T.eq(vim.fn.mode(), "v")
  T.eq(require("herdr_agent.context").render("{selection}"), "alpha\n  beta")
  T.eq(require("herdr_agent.context").render("{this}"), "this\n\nalpha\n  beta")
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
end)

T.test("builtin prompt picker renders configured prompts", function()
  Helpers.reset_modules()
  edit_fixture()
  require("herdr_agent.config").setup({
    context = { provider = "builtin" },
    prompts = { only = "Explain {file}" },
  })

  local original = vim.ui.select
  vim.ui.select = function(items, _, callback)
    local choice
    for _, item in ipairs(items) do
      if item.name == "only" then
        choice = item
      end
    end
    T.truthy(choice, "custom prompt was not offered")
    callback(choice)
  end
  local selected
  require("herdr_agent.context").select_prompt(function(text)
    selected = text
  end)
  vim.ui.select = original
  T.eq(selected, "Explain @lua/herdr_agent/init.lua")
end)
