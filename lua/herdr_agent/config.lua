local Util = require("herdr_agent.util")

local M = {}

local defaults = {
  executable = nil,
  agent = {
    kind = "codex",
    name = nil,
  },
  pane = {
    direction = "right",
    size = 0.30,
  },
  context = {
    provider = "auto",
    sidekick = {
      plugin = "sidekick.nvim",
    },
  },
  prompts = {
    buffers = "{buffers}",
    changes = "Can you review my changes?",
    diagnostics = "Can you help me fix the diagnostics in {file}?\n{diagnostics}",
    diagnostics_all = "Can you help me fix these diagnostics?\n{diagnostics_all}",
    document = "Add documentation to {function|line}",
    explain = "Explain {this}",
    file = "{file}",
    fix = "Can you fix {this}?",
    line = "{line}",
    optimize = "How can {this} be optimized?",
    position = "{position}",
    quickfix = "{quickfix}",
    review = "Can you review {file} for any issues or improvements?",
    selection = "{selection}",
    tests = "Can you write tests for {this}?",
  },
  keymaps = {
    toggle = false,
    open = false,
    send_this = false,
    send_file = false,
    send_selection = false,
    prompt = false,
  },
  max_context_bytes = 64 * 1024,
}

local options = vim.deepcopy(defaults)

local function fail(message)
  error("herdr-agent: " .. message, 3)
end

local function validate(opts)
  if opts.executable ~= nil and type(opts.executable) ~= "string" then
    fail("executable must be a string or nil")
  end

  if type(opts.agent.kind) ~= "string" or opts.agent.kind == "" then
    fail("agent.kind must be a non-empty string")
  end
  if opts.agent.name ~= nil and type(opts.agent.name) ~= "string" and type(opts.agent.name) ~= "function" then
    fail("agent.name must be a string, function, or nil")
  end
  if type(opts.agent.name) == "string" and not Util.valid_agent_name(opts.agent.name) then
    fail("agent.name must match [a-z][a-z0-9_-]{0,31}")
  end

  if not vim.tbl_contains({ "right", "down" }, opts.pane.direction) then
    fail("pane.direction must be 'right' or 'down'")
  end
  if type(opts.pane.size) ~= "number" or opts.pane.size < 0.1 or opts.pane.size > 0.9 then
    fail("pane.size must be a number between 0.1 and 0.9")
  end

  local provider = opts.context.provider
  if type(provider) == "string" then
    if not vim.tbl_contains({ "auto", "builtin", "sidekick" }, provider) then
      fail("context.provider must be 'auto', 'builtin', 'sidekick', or a provider table")
    end
  elseif type(provider) == "table" then
    if type(provider.render) ~= "function" or type(provider.select_prompt) ~= "function" then
      fail("a custom context provider must implement render() and select_prompt()")
    end
  else
    fail("context.provider must be a string or provider table")
  end

  if type(opts.prompts) ~= "table" then
    fail("prompts must be a table")
  end
  if type(opts.keymaps) ~= "table" then
    fail("keymaps must be a table")
  end
  for action, lhs in pairs(opts.keymaps) do
    if lhs ~= false and type(lhs) ~= "string" then
      fail(("keymaps.%s must be a string or false"):format(action))
    end
  end

  if type(opts.max_context_bytes) ~= "number" or opts.max_context_bytes <= 0 then
    fail("max_context_bytes must be a positive number")
  end
end

function M.setup(opts)
  options = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
  validate(options)
  return options
end

function M.get()
  return options
end

function M.defaults()
  return vim.deepcopy(defaults)
end

function M._reset()
  options = vim.deepcopy(defaults)
end

return M
