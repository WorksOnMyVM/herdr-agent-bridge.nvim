if vim.g.loaded_herdr_agent_bridge == 1 then
  return
end
vim.g.loaded_herdr_agent_bridge = 1

local commands = {
  HerdrAgentToggle = { method = "toggle" },
  HerdrAgentOpen = { method = "open" },
  HerdrAgentSendFile = { method = "send_file" },
  HerdrAgentSendThis = { method = "send_this", range = true, restore_selection = true },
  HerdrAgentSendSelection = { method = "send_selection", range = true, restore_selection = true },
  HerdrAgentPrompt = { method = "prompt", range = true, restore_selection = true },
}

local function restore_selection(args)
  if args.range == 0 then
    return
  end

  local first = vim.api.nvim_buf_get_mark(0, "<")
  local last = vim.api.nvim_buf_get_mark(0, ">")
  if first[1] == args.line1 and last[1] == args.line2 then
    vim.cmd("normal! gv")
    return
  end

  vim.api.nvim_win_set_cursor(0, { args.line1, 0 })
  vim.cmd("normal! V")
  vim.api.nvim_win_set_cursor(0, { args.line2, 0 })
end

for name, spec in pairs(commands) do
  vim.api.nvim_create_user_command(name, function(args)
    if spec.restore_selection then
      restore_selection(args)
    end
    require("herdr_agent")[spec.method]()
  end, { range = spec.range or false })
end
