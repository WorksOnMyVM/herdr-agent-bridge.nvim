local T = require("tests.testlib")
local Helpers = require("tests.helpers")

T.test("config exposes conservative defaults", function()
  Helpers.reset_modules()
  local Config = require("herdr_agent.config")
  local opts = Config.setup()
  T.eq(opts.pane.size, 0.30)
  T.eq(opts.context.provider, "auto")
  T.eq(opts.keymaps.toggle, false)
  T.eq(opts.keymaps.open, false)
end)

T.test("config validates pane size", function()
  Helpers.reset_modules()
  local Config = require("herdr_agent.config")
  local ok, err = pcall(Config.setup, { pane = { size = 0.95 } })
  T.eq(ok, false)
  T.matches(err, "pane%.size")
end)

T.test("config accepts a custom context provider", function()
  Helpers.reset_modules()
  local Config = require("herdr_agent.config")
  local provider = {
    render = function()
      return "context"
    end,
    select_prompt = function() end,
  }
  local opts = Config.setup({ context = { provider = provider } })
  T.eq(opts.context.provider, provider)
end)

T.test("config rejects an invalid static agent name", function()
  Helpers.reset_modules()
  local Config = require("herdr_agent.config")
  local ok, err = pcall(Config.setup, { agent = { name = "Bad Name" } })
  T.eq(ok, false)
  T.matches(err, "agent%.name must match")
end)
