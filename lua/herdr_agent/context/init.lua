local Config = require("herdr_agent.config")

local M = {}

local function resolve_provider()
  local configured = Config.get().context.provider
  if type(configured) == "table" then
    return configured
  end
  if configured == "builtin" then
    return require("herdr_agent.context.builtin")
  end

  local sidekick = require("herdr_agent.context.sidekick")
  if configured == "sidekick" then
    if not sidekick.available() then
      return nil, "the Sidekick context provider was requested but Sidekick is unavailable"
    end
    return sidekick
  end

  if sidekick.available() then
    return sidekick
  end
  return require("herdr_agent.context.builtin")
end

function M.render(template)
  local provider, err = resolve_provider()
  if not provider then
    return nil, err
  end
  return provider.render(template)
end

function M.select_prompt(callback)
  local provider, err = resolve_provider()
  if not provider then
    return nil, err
  end
  return provider.select_prompt(callback)
end

function M.provider_name()
  local provider = resolve_provider()
  return provider and (provider.name or "custom") or nil
end

return M
