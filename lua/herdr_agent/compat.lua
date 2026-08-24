local M = {}

function M.relpath(base, target)
  if vim.fs.relpath then
    return vim.fs.relpath(base, target)
  end

  base = vim.fs.normalize(base):gsub("/$", "")
  target = vim.fs.normalize(target)
  if target == base then
    return "."
  end
  local prefix = base .. "/"
  if target:sub(1, #prefix) == prefix then
    return target:sub(#prefix + 1)
  end
  return nil
end

return M
