local T = require("tests.testlib")
local Helpers = require("tests.helpers")

local function setup()
  Helpers.reset_modules()
  Helpers.herdr_env()
  require("herdr_agent.config").setup({ context = { provider = "builtin" } })
  return require("herdr_agent.herdr")
end

T.test("open focuses an existing agent", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","pane_id":"w1:p2","state":"idle"}]}}',
      stderr = "",
    },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 3
    end)
    T.eq(calls[1], { "herdr", "pane", "current", "--current" })
    T.eq(calls[2], { "herdr", "agent", "list" })
    T.eq(calls[3], { "herdr", "agent", "focus", "w1:p2" })
  end)
end)

T.test("open creates a 30 percent right-hand pane", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p3"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 5
    end)
    T.eq(calls[3][2], "pane")
    T.eq(calls[3][3], "split")
    T.eq(calls[3][8], "0.70")
    T.eq(calls[4][4], "nvim_w1")
    T.eq(calls[4][6], "codex")
    T.eq(calls[4][8], "w1:p3")
    T.eq(calls[5], { "herdr", "agent", "focus", "w1:p3" })
  end)
end)

T.test("agent_not_ready focuses the interactive startup pane", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p4"}}}', stderr = "" },
    {
      code = 1,
      stdout = "",
      stderr = '{"error":{"code":"agent_not_ready","message":"blocked during startup"}}',
    },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 5
    end)
    T.eq(calls[5], { "herdr", "agent", "focus", "w1:p4" })
  end)
end)

T.test("stage pastes context and focuses the agent", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","pane_id":"w1:p5","state":"idle"}]}}',
      stderr = "",
    },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.stage("@lua/example.lua")
    T.wait(function()
      return #calls == 4
    end)
    T.eq(calls[3], { "herdr", "pane", "send-text", "w1:p5", "\27[200~@lua/example.lua\n\27[201~" })
    T.eq(calls[4], { "herdr", "agent", "focus", "w1:p5" })
  end)
end)

T.test("stage never types into a blocked agent", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","pane_id":"w1:p6","state":"blocked"}]}}',
      stderr = "",
    },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.stage("must not be typed")
    T.wait(function()
      return #calls == 3
    end)
    T.eq(calls[3], { "herdr", "agent", "focus", "w1:p6" })
  end)
end)

T.test("agent discovery uses the live pane workspace", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response("w2", "w2:p1"),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","pane_id":"w1:p9","state":"idle"},{"agent":"codex","workspace_id":"w2","pane_id":"w2:p2","state":"idle"}]}}',
      stderr = "",
    },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 3
    end)
    T.eq(calls[3], { "herdr", "agent", "focus", "w2:p2" })
  end)
end)

T.test("invalid dynamic agent names are rejected before splitting", function()
  Helpers.reset_modules()
  Helpers.herdr_env()
  require("herdr_agent.config").setup({ agent = {
    name = function()
      return "Bad Name"
    end,
  } })
  local Herdr = require("herdr_agent.herdr")
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 2
    end)
    vim.wait(20)
    T.eq(#calls, 2)
  end)
end)

T.test("terminal control characters are rejected before transport", function()
  local Herdr = setup()
  Helpers.with_fake_system({}, function(calls)
    Herdr.stage("unsafe\27[201~payload")
    vim.wait(20)
    T.eq(#calls, 0)
  end)
end)

T.test("a missing Herdr executable is reported without a Lua error", function()
  local Herdr = setup()
  local original_system = vim.system
  local original_notify = vim.notify
  local message
  vim.system = function()
    error("ENOENT: herdr-not-found")
  end
  vim.notify = function(text)
    message = text
  end

  local ok, err = pcall(Herdr.open)
  vim.system = original_system
  vim.notify = original_notify

  T.eq(ok, true, err)
  T.matches(message, "ENOENT: herdr%-not%-found")
end)

T.test("a globally conflicting agent name is rejected before splitting", function()
  Helpers.reset_modules()
  Helpers.herdr_env()
  require("herdr_agent.config").setup({ agent = { name = "shared" } })
  local Herdr = require("herdr_agent.herdr")
  Helpers.with_fake_system({
    Helpers.current_pane_response("w2", "w2:p1"),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","name":"shared","workspace_id":"w1","pane_id":"w1:p9","state":"idle"}]}}',
      stderr = "",
    },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 2
    end)
    vim.wait(20)
    T.eq(#calls, 2)
  end)
end)
