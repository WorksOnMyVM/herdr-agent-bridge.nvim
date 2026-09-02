local Config = require("herdr_agent.config")
local Context = require("herdr_agent.context")
local Herdr = require("herdr_agent.herdr")
local Util = require("herdr_agent.util")

local M = {}

local function send(template)
  local text, err = Context.render(template)
  if not text or text == "" then
    Util.notify(err or "No context is available to send", vim.log.levels.WARN)
    return
  end
  Herdr.stage(text)
end

function M.setup(opts)
  local options = Config.setup(opts)
  require("herdr_agent.keymaps").apply(options.keymaps)
  return M
end

function M.open()
  Herdr.open()
end

function M.toggle()
  Herdr.toggle()
end

function M.send_file()
  send("{file}")
end

function M.send_this()
  send("{this}")
end

function M.send_selection()
  send("{selection}")
end

function M.prompt()
  local _, err = Context.select_prompt(function(text)
    if text and text ~= "" then
      Herdr.stage(text)
    end
  end)
  if err then
    Util.notify(err, vim.log.levels.ERROR)
  end
end

function M.context_provider()
  return Context.provider_name()
end

return M
