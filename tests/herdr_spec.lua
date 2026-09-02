local T = require("tests.testlib")
local Helpers = require("tests.helpers")

local function setup()
  Helpers.reset_modules()
  Helpers.herdr_env()
  require("herdr_agent.config").setup({ context = { provider = "builtin" } })
  return require("herdr_agent.herdr")
end

local function assert_split_target(call, caller_pane_id)
  T.eq({ call[1], call[2], call[3], call[4], call[5] }, {
    "herdr",
    "pane",
    "split",
    "--pane",
    caller_pane_id,
  })
  for _, argument in ipairs(call) do
    T.truthy(argument ~= "--current", "pane split must target the verified caller pane explicitly")
  end
end

local function agents_response(agents)
  return {
    code = 0,
    stdout = vim.json.encode({
      result = {
        agents = agents,
      },
    }),
    stderr = "",
  }
end

local function multiple_agents_response(opts)
  opts = opts or {}
  return agents_response({
    {
      agent = "codex",
      name = "nvim_one",
      pane_id = "w1:p2",
      tab_id = "w1:t1",
      workspace_id = "w1",
      state = opts.first_state or "idle",
    },
    {
      agent = opts.second_kind or "codex",
      name = "nvim_two",
      pane_id = "w1:p3",
      tab_id = opts.second_tab_id or "w1:t1",
      workspace_id = opts.second_workspace_id or "w1",
      state = opts.second_state or "idle",
    },
  })
end

T.test("open atomically reveals and focuses an existing agent", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p2","state":"idle"}]}}',
      stderr = "",
    },
    Helpers.current_pane_response(),
    Helpers.zoom_response(false, "w1:p2"),
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 4
    end)
    T.eq(calls[1], { "herdr", "pane", "current", "--current" })
    T.eq(calls[2], { "herdr", "agent", "list" })
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w1:p2", "--off" })
  end)
end)

T.test("toggle enters code view without focusing or restarting an existing agent", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p2","state":"idle"}]}}',
      stderr = "",
    },
    Helpers.current_pane_response(),
    Helpers.layout_response(false),
    Helpers.zoom_response(true, "w1:p1"),
  }, function(calls)
    Herdr.toggle()
    T.wait(function()
      return #calls == 5
    end)
    T.eq(calls[4], { "herdr", "pane", "layout", "--pane", "w1:p1" })
    T.eq(calls[5], { "herdr", "pane", "zoom", "--pane", "w1:p1", "--on" })
    for _, call in ipairs(calls) do
      T.truthy(call[3] ~= "focus", "entering code view must not focus the agent")
      T.truthy(call[3] ~= "start", "entering code view must not restart the agent")
      T.truthy(call[3] ~= "close", "entering code view must not close a pane")
    end
  end)
end)

T.test("toggle atomically restores the layout and focuses an existing agent", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    {
      code = 0,
      stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p2","state":"idle"}]}}',
      stderr = "",
    },
    Helpers.current_pane_response(),
    Helpers.layout_response(true),
    Helpers.zoom_response(false, "w1:p2"),
  }, function(calls)
    Herdr.toggle()
    T.wait(function()
      return #calls == 5
    end)
    T.eq(calls[4], { "herdr", "pane", "layout", "--pane", "w1:p1" })
    T.eq(calls[5], { "herdr", "pane", "zoom", "--pane", "w1:p2", "--off" })
  end)
end)

T.test("open creates a 30 percent right-hand pane", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    Helpers.current_pane_response(),
    Helpers.zoom_response(false, "w1:p1", { default_agent = false }),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p3"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "w1:p3"),
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 7
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w1:p1", "--off" })
    assert_split_target(calls[5], "w1:p1")
    T.eq(calls[5][9], "0.70")
    T.eq(calls[6][4], "nvim_w1_t1")
    T.eq(calls[6][6], "codex")
    T.eq(calls[6][8], "w1:p3")
    T.eq(calls[7], { "herdr", "pane", "zoom", "--pane", "w1:p3", "--off" })
  end)
end)

T.test("toggle creates and focuses an agent when the tab has none", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    Helpers.current_pane_response(),
    Helpers.zoom_response(false, "w1:p1", { default_agent = false }),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p3"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "w1:p3"),
  }, function(calls)
    Herdr.toggle()
    T.wait(function()
      return #calls == 7
    end)
    T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w1:p1", "--off" })
    assert_split_target(calls[5], "w1:p1")
    T.eq({ calls[6][1], calls[6][2], calls[6][3] }, { "herdr", "agent", "start" })
    T.eq(calls[7], { "herdr", "pane", "zoom", "--pane", "w1:p3", "--off" })
  end)
end)

T.test("agent creation fails closed when caller zoom-off is not confirmed", function()
  local Herdr = setup()
  Helpers.with_notifications(function(notifications)
    Helpers.with_fake_system({
      Helpers.current_pane_response(),
      { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
      Helpers.current_pane_response(),
      Helpers.zoom_response(true, "w1:p1", { default_agent = false }),
    }, function(calls)
      Herdr.toggle()
      T.wait(function()
        return #notifications == 1
      end)
      vim.wait(20)

      T.eq(#calls, 4)
      T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w1:p1", "--off" })
      for _, call in ipairs(calls) do
        T.truthy(call[3] ~= "split", "unconfirmed zoom-off must not split a pane")
        T.truthy(call[3] ~= "start", "unconfirmed zoom-off must not start an agent")
      end
    end)
  end)
end)

T.test("toggle ignores agents from other tabs when creating the current tab agent", function()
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
    Helpers.zoom_response(false, "w1:p10", {
      tab_id = "w1:t2",
      caller_pane_id = "w1:p10",
      default_agent = false,
    }),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p11"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "w1:p11", {
      tab_id = "w1:t2",
      caller_pane_id = "w1:p10",
    }),
  }, function(calls)
    Herdr.toggle()
    T.wait(function()
      return #calls == 7
    end)
    T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w1:p10", "--off" })
    assert_split_target(calls[5], "w1:p10")
    T.eq(calls[6][4], "nvim_w1_t2")
    T.eq(calls[6][8], "w1:p11")
    T.eq(calls[7], { "herdr", "pane", "zoom", "--pane", "w1:p11", "--off" })
  end)
end)

T.test("rapid toggles serialize and return to agent view", function()
  local Herdr = setup()
  local agent_list = {
    code = 0,
    stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p2","state":"idle"}]}}',
    stderr = "",
  }
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    agent_list,
    Helpers.current_pane_response(),
    Helpers.layout_response(false),
    Helpers.zoom_response(true, "w1:p1"),
    Helpers.current_pane_response(),
    agent_list,
    Helpers.current_pane_response(),
    Helpers.layout_response(true),
    Helpers.zoom_response(false, "w1:p2"),
  }, function(calls)
    Herdr.toggle()
    Herdr.toggle()
    T.wait(function()
      return #calls == 10
    end)

    T.eq(calls[1], { "herdr", "pane", "current", "--current" })
    T.eq(calls[2], { "herdr", "agent", "list" })
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "pane", "layout", "--pane", "w1:p1" })
    T.eq(calls[5], { "herdr", "pane", "zoom", "--pane", "w1:p1", "--on" })
    T.eq(calls[6], { "herdr", "pane", "current", "--current" })
    T.eq(calls[7], { "herdr", "agent", "list" })
    T.eq(calls[8], { "herdr", "pane", "current", "--current" })
    T.eq(calls[9], { "herdr", "pane", "layout", "--pane", "w1:p1" })
    T.eq(calls[10], { "herdr", "pane", "zoom", "--pane", "w1:p2", "--off" })
    for _, call in ipairs(calls) do
      T.truthy(call[3] ~= "start", "repeated toggle must not restart the existing agent")
    end
  end)
end)

T.test("toggle followed immediately by stage serializes and ends in agent view", function()
  local Herdr = setup()
  local agent_list = {
    code = 0,
    stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p2","state":"idle"}]}}',
    stderr = "",
  }
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    agent_list,
    Helpers.current_pane_response(),
    Helpers.layout_response(false),
    Helpers.zoom_response(true, "w1:p1"),
    Helpers.current_pane_response(),
    agent_list,
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "w1:p2"),
  }, function(calls)
    Herdr.toggle()
    Herdr.stage("@lua/example.lua")
    T.wait(function()
      return #calls == 10
    end)

    T.eq(calls[1], { "herdr", "pane", "current", "--current" })
    T.eq(calls[2], { "herdr", "agent", "list" })
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "pane", "layout", "--pane", "w1:p1" })
    T.eq(calls[5], { "herdr", "pane", "zoom", "--pane", "w1:p1", "--on" })
    T.eq(calls[6], { "herdr", "pane", "current", "--current" })
    T.eq(calls[7], { "herdr", "agent", "list" })
    T.eq(calls[8], { "herdr", "pane", "current", "--current" })
    T.eq(calls[9], {
      "herdr",
      "pane",
      "send-text",
      "w1:p2",
      "\27[200~@lua/example.lua\n\27[201~",
    })
    T.eq(calls[10], { "herdr", "pane", "zoom", "--pane", "w1:p2", "--off" })
  end)
end)

T.test("stage followed immediately by toggle serializes and ends in code view", function()
  local Herdr = setup()
  local agent_list = {
    code = 0,
    stdout = '{"result":{"agents":[{"agent":"codex","workspace_id":"w1","tab_id":"w1:t1","pane_id":"w1:p2","state":"idle"}]}}',
    stderr = "",
  }
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    agent_list,
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "w1:p2"),
    Helpers.current_pane_response(),
    agent_list,
    Helpers.current_pane_response(),
    Helpers.layout_response(false, { focused_pane_id = "w1:p2" }),
    Helpers.zoom_response(true, "w1:p1"),
  }, function(calls)
    Herdr.stage("@lua/example.lua")
    Herdr.toggle()
    T.wait(function()
      return #calls == 10
    end)

    T.eq(calls[1], { "herdr", "pane", "current", "--current" })
    T.eq(calls[2], { "herdr", "agent", "list" })
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], {
      "herdr",
      "pane",
      "send-text",
      "w1:p2",
      "\27[200~@lua/example.lua\n\27[201~",
    })
    T.eq(calls[5], { "herdr", "pane", "zoom", "--pane", "w1:p2", "--off" })
    T.eq(calls[6], { "herdr", "pane", "current", "--current" })
    T.eq(calls[7], { "herdr", "agent", "list" })
    T.eq(calls[8], { "herdr", "pane", "current", "--current" })
    T.eq(calls[9], { "herdr", "pane", "layout", "--pane", "w1:p1" })
    T.eq(calls[10], { "herdr", "pane", "zoom", "--pane", "w1:p1", "--on" })
  end)
end)

T.test("a malformed queued operation fails closed without starving the FIFO", function()
  local Herdr = setup()
  local malformed_agents = agents_response({ "bad" })
  local valid_agents = agents_response({
    {
      agent = "codex",
      name = "nvim_one",
      pane_id = "w1:p2",
      tab_id = "w1:t1",
      workspace_id = "w1",
      state = "idle",
    },
  })
  Helpers.with_notifications(function(notifications)
    Helpers.with_fake_system({
      Helpers.current_pane_response(),
      malformed_agents,
      Helpers.current_pane_response(),
      valid_agents,
      Helpers.current_pane_response(),
      Helpers.zoom_response(false, "w1:p2"),
    }, function(calls)
      Herdr.open()
      Herdr.open()
      T.wait(function()
        return #calls == 6 and #notifications >= 1
      end)
      vim.wait(20)

      T.eq(#calls, 6)
      T.eq(calls[1], { "herdr", "pane", "current", "--current" })
      T.eq(calls[2], { "herdr", "agent", "list" })
      T.eq(calls[3], { "herdr", "pane", "current", "--current" })
      T.eq(calls[4], { "herdr", "agent", "list" })
      T.eq(calls[5], { "herdr", "pane", "current", "--current" })
      T.eq(calls[6], { "herdr", "pane", "zoom", "--pane", "w1:p2", "--off" })
      for index, call in ipairs(calls) do
        if index < 3 then
          T.truthy(call[3] ~= "zoom", "the malformed operation must fail closed")
        end
        T.truthy(call[3] ~= "split", "malformed agent data must not create a pane")
        T.truthy(call[3] ~= "start", "malformed agent data must not start an agent")
      end
    end)
  end)
end)

T.test("multi-agent selection revalidates the live zoomed layout before reveal", function()
  local Herdr = setup()
  local layout_opts = { agent_pane_ids = { "w1:p2", "w1:p3" } }
  Helpers.with_fake_select(function(select)
    Helpers.with_fake_system({
      Helpers.current_pane_response(),
      multiple_agents_response(),
      Helpers.current_pane_response(),
      Helpers.layout_response(true, layout_opts),
      Helpers.current_pane_response(),
      multiple_agents_response(),
      Helpers.layout_response(true, layout_opts),
      Helpers.zoom_response(false, "w1:p3", layout_opts),
    }, function(calls)
      Herdr.toggle()
      T.wait(select.pending)
      T.eq(#calls, 4)

      select.choose(2)
      T.wait(function()
        return #calls == 8
      end)

      T.eq(calls[5], { "herdr", "pane", "current", "--current" })
      T.eq(calls[6], { "herdr", "agent", "list" })
      T.eq(calls[7], { "herdr", "pane", "layout", "--pane", "w1:p1" })
      T.eq(calls[8], { "herdr", "pane", "zoom", "--pane", "w1:p3", "--off" })
    end)
  end)
end)

T.test("multi-agent selection fails closed when caller scope drifts", function()
  local Herdr = setup()
  local layout_opts = { agent_pane_ids = { "w1:p2", "w1:p3" } }
  Helpers.with_notifications(function(notifications)
    Helpers.with_fake_select(function(select)
      Helpers.with_fake_system({
        Helpers.current_pane_response(),
        multiple_agents_response(),
        Helpers.current_pane_response(),
        Helpers.layout_response(true, layout_opts),
        Helpers.current_pane_response("w1", "w1:p10", "w1:t2"),
        Helpers.layout_response(true, layout_opts),
      }, function(calls)
        Herdr.toggle()
        T.wait(select.pending)
        select.choose(2)
        T.wait(function()
          return #notifications == 1
        end)
        vim.wait(20)

        T.eq(#calls, 5)
        T.eq(calls[5], { "herdr", "pane", "current", "--current" })
        for _, call in ipairs(calls) do
          T.truthy(call[3] ~= "zoom", "scope drift must not reveal the selected agent")
        end
      end)
    end)
  end)
end)

for _, definition in ipairs({
  {
    name = "the tab is no longer zoomed",
    response = function()
      return Helpers.layout_response(false, { agent_pane_ids = { "w1:p2", "w1:p3" } })
    end,
  },
  {
    name = "the caller no longer owns focus",
    response = function()
      return Helpers.layout_response(true, {
        agent_pane_ids = { "w1:p2", "w1:p3" },
        focused_pane_id = "w1:p3",
      })
    end,
  },
  {
    name = "the selected agent left the layout",
    response = function()
      return Helpers.layout_response(true, { agent_pane_ids = { "w1:p2" } })
    end,
  },
}) do
  local scenario = definition
  T.test("multi-agent selection fails closed when " .. scenario.name, function()
    local Herdr = setup()
    local layout_opts = { agent_pane_ids = { "w1:p2", "w1:p3" } }
    Helpers.with_notifications(function(notifications)
      Helpers.with_fake_select(function(select)
        Helpers.with_fake_system({
          Helpers.current_pane_response(),
          multiple_agents_response(),
          Helpers.current_pane_response(),
          Helpers.layout_response(true, layout_opts),
          Helpers.current_pane_response(),
          multiple_agents_response(),
          scenario.response(),
          Helpers.zoom_response(false, "w1:p3", layout_opts),
        }, function(calls)
          Herdr.toggle()
          T.wait(select.pending)
          select.choose(2)
          T.wait(function()
            return #notifications == 1
          end)
          vim.wait(20)

          T.eq(#calls, 7)
          T.eq(calls[5], { "herdr", "pane", "current", "--current" })
          T.eq(calls[6], { "herdr", "agent", "list" })
          T.eq(calls[7], { "herdr", "pane", "layout", "--pane", "w1:p1" })
          for _, call in ipairs(calls) do
            T.truthy(call[3] ~= "zoom", "layout drift must not reveal the selected agent")
          end
        end)
      end)
    end)
  end)
end

T.test("multi-agent open revalidates the selected agent before reveal", function()
  local Herdr = setup()
  local layout_opts = { agent_pane_ids = { "w1:p2", "w1:p3" } }
  Helpers.with_fake_select(function(select)
    Helpers.with_fake_system({
      Helpers.current_pane_response(),
      multiple_agents_response(),
      Helpers.current_pane_response(),
      multiple_agents_response(),
      Helpers.layout_response(false, layout_opts),
      Helpers.zoom_response(false, "w1:p3", layout_opts),
    }, function(calls)
      Herdr.open()
      T.wait(select.pending)
      T.eq(#calls, 2)

      select.choose(2)
      T.wait(function()
        return #calls == 6
      end)

      T.eq(calls[3], { "herdr", "pane", "current", "--current" })
      T.eq(calls[4], { "herdr", "agent", "list" })
      T.eq(calls[5], { "herdr", "pane", "layout", "--pane", "w1:p1" })
      T.eq(calls[6], { "herdr", "pane", "zoom", "--pane", "w1:p3", "--off" })
    end)
  end)
end)

T.test("multi-agent open fails closed when the selected agent moves during the picker", function()
  local Herdr = setup()
  Helpers.with_notifications(function(notifications)
    Helpers.with_fake_select(function(select)
      Helpers.with_fake_system({
        Helpers.current_pane_response(),
        multiple_agents_response(),
        Helpers.current_pane_response(),
        multiple_agents_response({ second_tab_id = "w1:t2" }),
      }, function(calls)
        Herdr.open()
        T.wait(select.pending)
        select.choose(2)
        T.wait(function()
          return #notifications == 1
        end)
        vim.wait(20)

        T.eq(#calls, 4)
        T.eq(calls[3], { "herdr", "pane", "current", "--current" })
        T.eq(calls[4], { "herdr", "agent", "list" })
        T.matches(notifications[1].message, "selected Herdr agent moved or stopped")
        for _, call in ipairs(calls) do
          T.truthy(call[3] ~= "zoom", "a stale picker selection must not reveal an agent")
        end
      end)
    end)
  end)
end)

T.test("multi-agent stage fails closed when the selected agent moves during the picker", function()
  local Herdr = setup()
  Helpers.with_notifications(function(notifications)
    Helpers.with_fake_select(function(select)
      Helpers.with_fake_system({
        Helpers.current_pane_response(),
        multiple_agents_response(),
        Helpers.current_pane_response(),
        multiple_agents_response({ second_tab_id = "w1:t2" }),
      }, function(calls)
        Herdr.stage("must not be typed")
        T.wait(select.pending)
        select.choose(2)
        T.wait(function()
          return #notifications == 1
        end)
        vim.wait(20)

        T.eq(#calls, 4)
        T.eq(calls[3], { "herdr", "pane", "current", "--current" })
        T.eq(calls[4], { "herdr", "agent", "list" })
        T.matches(notifications[1].message, "selected Herdr agent moved or stopped")
        for _, call in ipairs(calls) do
          T.truthy(call[3] ~= "send-text", "a stale picker selection must not receive context")
          T.truthy(call[3] ~= "zoom", "a stale picker selection must not be revealed")
        end
      end)
    end)
  end)
end)

T.test("multi-agent stage honors a freshly blocked selected agent", function()
  local Herdr = setup()
  local layout_opts = { agent_pane_ids = { "w1:p2", "w1:p3" } }
  Helpers.with_notifications(function(notifications)
    Helpers.with_fake_select(function(select)
      Helpers.with_fake_system({
        Helpers.current_pane_response(),
        multiple_agents_response(),
        Helpers.current_pane_response(),
        multiple_agents_response({ second_state = "blocked" }),
        Helpers.layout_response(false, layout_opts),
        Helpers.zoom_response(false, "w1:p3", layout_opts),
      }, function(calls)
        Herdr.stage("must not be typed")
        T.wait(select.pending)
        select.choose(2)
        T.wait(function()
          return #calls == 6 and #notifications == 1
        end)

        T.eq(calls[3], { "herdr", "pane", "current", "--current" })
        T.eq(calls[4], { "herdr", "agent", "list" })
        T.eq(calls[5], { "herdr", "pane", "layout", "--pane", "w1:p1" })
        T.eq(calls[6], { "herdr", "pane", "zoom", "--pane", "w1:p3", "--off" })
        T.matches(notifications[1].message, "waiting for input")
        for _, call in ipairs(calls) do
          T.truthy(call[3] ~= "send-text", "fresh blocked state must prevent sending context")
        end
      end)
    end)
  end)
end)

T.test("agent_not_ready focuses the interactive startup pane", function()
  local Herdr = setup()
  Helpers.with_fake_system({
    Helpers.current_pane_response(),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    Helpers.current_pane_response(),
    Helpers.zoom_response(false, "w1:p1", { default_agent = false }),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p4"}}}', stderr = "" },
    {
      code = 1,
      stdout = "",
      stderr = '{"error":{"code":"agent_not_ready","message":"blocked during startup"}}',
    },
    Helpers.zoom_response(false, "w1:p4"),
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 7
    end)
    T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w1:p1", "--off" })
    T.eq(calls[7], { "herdr", "pane", "zoom", "--pane", "w1:p4", "--off" })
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
    Helpers.zoom_response(false, "w1:p5"),
  }, function(calls)
    Herdr.stage("@lua/example.lua")
    T.wait(function()
      return #calls == 5
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "pane", "send-text", "w1:p5", "\27[200~@lua/example.lua\n\27[201~" })
    T.eq(calls[5], { "herdr", "pane", "zoom", "--pane", "w1:p5", "--off" })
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
    Helpers.zoom_response(false, "w1:p6"),
  }, function(calls)
    Herdr.stage("must not be typed")
    T.wait(function()
      return #calls == 4
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w1:p6", "--off" })
    for _, call in ipairs(calls) do
      T.truthy(call[3] ~= "send-text", "blocked stage must not send context")
    end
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
    Helpers.zoom_response(false, "w2:p2", { workspace_id = "w2" }),
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 4
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w2:p2", "--off" })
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
    Helpers.zoom_response(false, "w1:p10", {
      tab_id = "w1:t2",
      caller_pane_id = "w1:p10",
      default_agent = false,
    }),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p11"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "w1:p11", {
      tab_id = "w1:t2",
      caller_pane_id = "w1:p10",
    }),
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 7
    end)
    T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w1:p10", "--off" })
    assert_split_target(calls[5], "w1:p10")
    T.eq({ calls[6][1], calls[6][2], calls[6][3] }, { "herdr", "agent", "start" })
    T.eq(calls[6][4], "nvim_w1_t2")
    T.eq(calls[6][8], "w1:p11")
    T.eq(calls[7], { "herdr", "pane", "zoom", "--pane", "w1:p11", "--off" })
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
    Helpers.zoom_response(false, "w1:p10", {
      tab_id = "w1:t2",
      caller_pane_id = "w1:p10",
      default_agent = false,
    }),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p11"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "w1:p11", {
      tab_id = "w1:t2",
      caller_pane_id = "w1:p10",
    }),
  }, function(calls)
    Herdr.stage("@lua/example.lua")
    T.wait(function()
      return #calls == 8
    end)
    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w1:p10", "--off" })
    assert_split_target(calls[5], "w1:p10")
    T.eq(calls[7], {
      "herdr",
      "pane",
      "send-text",
      "w1:p11",
      "\27[200~@lua/example.lua\n\27[201~",
    })
    T.eq(calls[8], { "herdr", "pane", "zoom", "--pane", "w1:p11", "--off" })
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
    Helpers.zoom_response(false, "w1:p1", { default_agent = false }),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w1:p3"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "w1:p3"),
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 7
    end)

    T.eq(calls[3], { "herdr", "pane", "current", "--current" })
    T.eq(calls[4], { "herdr", "pane", "zoom", "--pane", "w1:p1", "--off" })
    assert_split_target(calls[5], "w1:p1")
    T.eq(calls[6], {
      "herdr",
      "agent",
      "start",
      "nvim_w1_t1_2",
      "--kind",
      "codex",
      "--pane",
      "w1:p3",
    })
    T.eq(calls[7], { "herdr", "pane", "zoom", "--pane", "w1:p3", "--off" })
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
    Helpers.zoom_response(false, "w7:p4", {
      workspace_id = "w7",
      tab_id = "w7:t9",
      caller_pane_id = "w7:p4",
      default_agent = false,
    }),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"w7:p5"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "w7:p5", {
      workspace_id = "w7",
      tab_id = "w7:t9",
      caller_pane_id = "w7:p4",
    }),
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 7
    end)
    T.eq(received, { "w7", "w7:t9" })
    T.eq(calls[6][4], "nvim_custom")
  end)
end)

T.test("long tab IDs produce distinct valid default agent names", function()
  local Herdr = setup()
  local prefix = "workspace-with-a-very-long-shared-prefix"
  Helpers.with_fake_system({
    Helpers.current_pane_response("workspace", "workspace:p1", prefix .. "-one"),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    Helpers.current_pane_response("workspace", "workspace:p1", prefix .. "-one"),
    Helpers.zoom_response(false, "workspace:p1", {
      workspace_id = "workspace",
      tab_id = prefix .. "-one",
      caller_pane_id = "workspace:p1",
      default_agent = false,
    }),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"workspace:p2"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "workspace:p2", {
      workspace_id = "workspace",
      tab_id = prefix .. "-one",
      caller_pane_id = "workspace:p1",
    }),
    Helpers.current_pane_response("workspace", "workspace:p3", prefix .. "-two"),
    { code = 0, stdout = '{"result":{"agents":[]}}', stderr = "" },
    Helpers.current_pane_response("workspace", "workspace:p3", prefix .. "-two"),
    Helpers.zoom_response(false, "workspace:p3", {
      workspace_id = "workspace",
      tab_id = prefix .. "-two",
      caller_pane_id = "workspace:p3",
      default_agent = false,
    }),
    { code = 0, stdout = '{"result":{"pane":{"pane_id":"workspace:p4"}}}', stderr = "" },
    { code = 0, stdout = '{"type":"ok"}', stderr = "" },
    Helpers.zoom_response(false, "workspace:p4", {
      workspace_id = "workspace",
      tab_id = prefix .. "-two",
      caller_pane_id = "workspace:p3",
    }),
  }, function(calls)
    Herdr.open()
    T.wait(function()
      return #calls == 7
    end)
    Herdr.open()
    T.wait(function()
      return #calls == 14
    end)

    local first = calls[6][4]
    local second = calls[13][4]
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
