local root = vim.g.herdr_agent_test_root
if not root then
  root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
  vim.g.herdr_agent_test_root = root
  vim.opt.runtimepath:prepend(root)
  vim.opt.runtimepath:prepend(root .. "/tests")
end

for _, spec in ipairs({
  "config_spec.lua",
  "context_builtin_spec.lua",
  "context_sidekick_spec.lua",
  "herdr_spec.lua",
  "public_spec.lua",
}) do
  dofile(root .. "/tests/" .. spec)
end

require("tests.testlib").run()
