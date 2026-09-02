local M = {}

local installed = {}

local definitions = {
  toggle = { modes = { "n" }, method = "toggle", desc = "Toggle Agent / Code View" },
  open = { modes = { "n" }, method = "open", desc = "Open/Focus Herdr Agent" },
  send_this = { modes = { "n", "x" }, method = "send_this", desc = "Send This to Herdr Agent" },
  send_file = { modes = { "n" }, method = "send_file", desc = "Send File to Herdr Agent" },
  send_selection = { modes = { "x" }, method = "send_selection", desc = "Send Selection to Herdr Agent" },
  prompt = { modes = { "n", "x" }, method = "prompt", desc = "Select Prompt for Herdr Agent" },
}

local function clear()
  for _, mapping in ipairs(installed) do
    for _, mode in ipairs(mapping.modes) do
      pcall(vim.keymap.del, mode, mapping.lhs)
    end
  end
  installed = {}
end

function M.apply(config)
  clear()
  for action, definition in pairs(definitions) do
    local lhs = config[action]
    if type(lhs) == "string" and lhs ~= "" then
      vim.keymap.set(definition.modes, lhs, function()
        require("herdr_agent")[definition.method]()
      end, { desc = definition.desc })
      installed[#installed + 1] = { modes = definition.modes, lhs = lhs }
    end
  end
end

function M._clear()
  clear()
end

return M
