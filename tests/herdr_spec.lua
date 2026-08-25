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
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p2","state":"idle"}]}}',
      stderr = "",
    },
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 4
    end)
    T.eq(calls[1], { "herdr", "pane", "current", "--current" })
    T.eq(calls[2], { "herdr", "agent", "list" })
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "agent", "focus", "w1:p2" })
  end)
end)

T.test("open creates a 30 percent right-hand pane", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p3"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 6
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4][2], "pane")
    T.eq(calls[4][3], "split")
    T.eq(calls[4][8], "0.70")
    T.eq(calls[5][4], "nvim_w1_t1")
    T.eq(calls[5][6], "codex")
    T.eq(calls[5][8], "w1:p3")
    T.eq(calls[6], { "herdr", "agent", "focus", "w1:p3" })
  end)
end)

T.test("agent_not_ready focuses the interactive startup pane", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    Helpers.current_pane_response(),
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
      return #calls == 6
    end)
    T.eq(calls[6], { "herdr", "agent", "focus", "w1:p4" })
  end)
end)

T.test("stage pastes context and focuses the agent", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p5","state":"idle"}]}}',
      stderr = "",
    },
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.stage("@lua/example.lua")
    T.wait(function()
      return #calls == 5
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "pane", "send-text", "w1:p5", "\27[200~@lua/example.lua\n\27[201~" })
    T.eq(calls[5], { "herdr", "agent", "focus", "w1:p5" })
  end)
end)

T.test("stage never types into a blocked agent", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p6","state":"blocked"}]}}',
      stderr = "",
    },
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.stage("must not be typed")
    T.wait(function()
      return #calls == 4
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "agent", "focus", "w1:p6" })
  end)
end)

T.test("agent discovery uses the live pane workspace", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response("w2", "w2:p1"),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p9","state":"idle"},{"agent":"codex","workspace_id":"w2","tab_id":"w2:t1","pane_id":"w2:p2","state":"idle"}]}}',
      stderr = "",
    },
    Helpers.current_pane_response("w2", "w2:p1"),
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 4
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "agent", "focus", "w2:p2" })
  end)
end)

T.test("open creates an agent in the caller tab instead of focusing another tab", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    {
      code = 0,
      stdout = vim.json.encode({
        result = {
          pane = {
            pane_id = "w1:p10",
            tab_id = "w1:t2",
            workspace_id = "w1",
          },
        },
      }),
      stderr = "",
    },
    {
      code = 0,
      stdout = vim.json.encode({
        result = {
          agents = {
            {
              agent = "codex",
              name = "nvim_w1",
              pane_id = "w1:p2",
              tab_id = "w1:t1",
              workspace_id = "w1",
              state = "idle",
            },
          },
        },
      }),
      stderr = "",
    },
    Helpers.current_pane_response("w1", "w1:p10", "w1:t2"),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p11"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls >= 4
    end)

    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq({ calls[4][1], calls[4][2], calls[4][3] }, { "herdr", "pane", "split" })

    T.wait(function()
      return #calls == 6
    end)
    T.eq({ calls[5][1], calls[5][2], calls[5][3] }, { "herdr", "agent", "start" })
    T.eq(calls[5][4], "nvim_w1_t2")
    T.eq(calls[5][8], "w1:p11")
    T.eq(calls[6], { "herdr", "agent", "focus", "w1:p11" })
  end)
end)

T.test("stage never sends context to an agent in another tab", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response("w1", "w1:p10", "w1:t2"),
    {
      code = 0,
      stdout = vim.json.encode({
        result = {
          agents = {
            {
              agent = "codex",
              name = "nvim_w1",
              pane_id = "w1:p2",
              tab_id = "w1:t1",
              workspace_id = "w1",
              state = "idle",
            },
          },
        },
      }),
      stderr = "",
    },
    Helpers.current_pane_response("w1", "w1:p10", "w1:t2"),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p11"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.stage("@lua/example.lua")
    T.wait(function()
      return #calls == 7
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq({ calls[4][1], calls[4][2], calls[4][3] }, { "herdr", "pane", "split" })
    T.eq(calls[6], {
      "herdr",
      "pane",
      "send-text",
      "w1:p11",
      "\27[200~@lua/example.lua\n\27[201~",
    })
    T.eq(calls[7], { "herdr", "agent", "focus", "w1:p11" })
  end)
end)

T.test("scope changes during discovery ask the caller to retry", function()
  local Herdr = setup()
  Helpers.with_notifications(function(notifications)
    Helpers.with_fake_system({
      Helpers.current_pane_response("w1", "w1:p1", "w1:t1"),
      {
        code = 0,
        stdout = vim.json.encode({
          result = {
            agents = {
              {
                agent = "codex",
                name = "nvim_w1_t1",
                pane_id = "w1:p2",
                tab_id = "w1:t1",
                workspace_id = "w1",
                state = "idle",
              },
            },
          },
        }),
        stderr = "",
      },
      Helpers.current_pane_response("w1", "w1:p10", "w1:t2"),
    }, function(calls)
      Herdr.open()
      T.wait(function()
        return #notifications == 1
      end)
      vim.wait(20)

      T.eq(#calls, 3)
      T.eq(calls[3], { "herdr", "pane", "current", "--current" })
      T.matches(notifications[1].message, "moved to another tab")
      T.matches(notifications[1].message, "retry")
      for _, call in ipairs(calls) do
        T.truthy(call[3] ~= "focus", "scope drift must not focus an agent")
        T.truthy(call[3] ~= "split", "scope drift must not split a pane")
      end
    end)
  end)
end)

T.test("a moved default-name agent is disambiguated in its original tab", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response("w1", "w1:p1", "w1:t1"),
    {
      code = 0,
      stdout = vim.json.encode({
        result = {
          agents = {
            {
              agent = "codex",
              name = "nvim_w1_t1",
              pane_id = "w1:p9",
              tab_id = "w1:t2",
              workspace_id = "w1",
              state = "idle",
            },
          },
        },
      }),
      stderr = "",
    },
    Helpers.current_pane_response("w1", "w1:p1", "w1:t1"),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p3"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 6
    end)

    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq({ calls[4][1], calls[4][2], calls[4][3] }, { "herdr", "pane", "split" })
    T.eq(calls[5], {
      "herdr",
      "agent",
      "start",
      "nvim_w1_t1_2",
      "--kind",
      "codex",
      "--pane",
      "w1:p3",
    })
    T.eq(calls[6], { "herdr", "agent", "focus", "w1:p3" })
  end)
end)

T.test("missing current tab context fails closed", function()
  local Herdr = setup()
  Helpers.with_notifications(function(notifications)
    Helpers.with_fake_system({
      {
        code = 0,
        stdout = '{"result":{"pane":{"pane_id":"w1:p1","workspace_id":"w1"}}}',
        stderr = "",
      },
    }, function(calls)
      Herdr.open()
      T.wait(function()
        return #notifications == 1
      end)
      T.eq(#calls, 1)
      T.matches(notifications[1].message, "pane, tab, and workspace context")
    end)
  end)
end)

T.test("dynamic agent names receive workspace and tab IDs", function()
  Helpers.reset_modules()
  Helpers.herdr_env()
  local received
  require("herdr_agent.config").setup({
    context = { provider = "builtin" },
    agent = {
      name = function(workspace_id, tab_id)
        received = { workspace_id, tab_id }
        return "nvim_custom"
      end,
    },
  })
  local Herdr = require("herdr_agent.herdr")
  Helpers.with_fake_system({
    Helpers.current_pane_response("w7", "w7:p4", "w7:t9"),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    Helpers.current_pane_response("w7", "w7:p4", "w7:t9"),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w7:p5"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 6
    end)
    T.eq(received, { "w7", "w7:t9" })
    T.eq(calls[5][4], "nvim_custom")
  end)
end)

T.test("long tab IDs produce distinct valid default agent names", function()
  local Herdr = setup()
  local prefix = "workspace-with-a-very-long-shared-prefix"
  Helpers.with_fake_system({
    Helpers.current_pane_response("workspace", "workspace:p1", prefix .. "-one"),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    Helpers.current_pane_response("workspace", "workspace:p1", prefix .. "-one"),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"workspace:p2"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.current_pane_response("workspace", "workspace:p3", prefix .. "-two"),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    Helpers.current_pane_response("workspace", "workspace:p3", prefix .. "-two"),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"workspace:p4"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 6
    end)
    Herdr.open()
    T.wait(function()
      return #calls == 12
    end)

    local first = calls[5][4]
    local second = calls[11][4]
    T.eq(#first, 32)
    T.eq(#second, 32)
    T.truthy(first ~= second)
    T.matches(first, "^nvim_[a-z0-9_-]+$")
    T.matches(second, "^nvim_[a-z0-9_-]+$")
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
    Helpers.current_pane_response(),
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 3
    end)
    vim.wait(20)
    T.eq(#calls, 3)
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

T.test("a configured globally conflicting agent name is rejected before splitting", function()
  Helpers.reset_modules()
  Helpers.herdr_env()
  require("herdr_agent.config").setup({ agent = { name = "shared" } })
  local Herdr = require("herdr_agent.herdr")
  Helpers.with_notifications(function(notifications)
    Helpers.with_fake_system({
      Helpers.current_pane_response("w2", "w2:p1"),
      {
        code = 0,
        stdout = '{"result":{"agents":[{"agent":"codex","name":"shared","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p9","state":"idle"}]}}',
        stderr = "",
      },
      Helpers.current_pane_response("w2", "w2:p1"),
    }, function(calls)
      Herdr.open()
      T.wait(function()
        return #notifications == 1
      end)
      vim.wait(20)
      T.eq(#calls, 3)
      T.matches(notifications[1].message, "already used globally")
      for _, call in ipairs(calls) do
        T.truthy(call[3] ~= "split", "configured global conflict must not split a pane")
      end
    end)
  end)
end)
