local M = {}

local TITLE = "Herdr Agent"

function M.notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = TITLE })
end

function M.error_text(result)
  local message = vim.trim(result.stderr or "")
  if message == "" then
    message = vim.trim(result.stdout or "")
  end
  return message ~= "" and message or ("command exited with code %d"):format(result.code or -1)
end

function M.json(text)
  local ok, value = pcall(vim.json.decode, text or "")
  if ok and type(value) == "table" then
    return value
  end
  return nil
end

function M.valid_agent_name(name)
  return type(name) == "string" and #name <= 32 and name:match("^[a-z][a-z0-9_-]*$") ~= nil
end

return M
