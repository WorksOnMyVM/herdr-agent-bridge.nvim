vim.opt.loadplugins = false
vim.g.mapleader = " "
vim.notify = function() end

local source = debug.getinfo(1, "S").source:sub(2)
local root = vim.fn.fnamemodify(source, ":p:h:h")
vim.g.herdr_agent_test_root = root
vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:prepend(root .. "/tests")
