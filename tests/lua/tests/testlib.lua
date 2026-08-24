local M = {
  cases = {},
}

function M.test(name, callback)
  M.cases[#M.cases + 1] = { name = name, callback = callback }
end

function M.eq(actual, expected, message)
  if not vim.deep_equal(actual, expected) then
    error(message or ("expected %s, got %s"):format(vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

function M.truthy(value, message)
  if not value then
    error(message or ("expected a truthy value, got %s"):format(vim.inspect(value)), 2)
  end
end

function M.matches(value, pattern, message)
  if type(value) ~= "string" or not value:match(pattern) then
    error(message or ("expected %s to match %s"):format(vim.inspect(value), pattern), 2)
  end
end

function M.wait(predicate, message)
  if not vim.wait(1000, predicate, 5) then
    error(message or "timed out", 2)
  end
end

function M.run()
  local failures = {}
  for _, case in ipairs(M.cases) do
    local ok, err = xpcall(case.callback, debug.traceback)
    if ok then
      io.stdout:write("ok - " .. case.name .. "\n")
    else
      failures[#failures + 1] = { name = case.name, err = err }
      io.stdout:write("not ok - " .. case.name .. "\n")
    end
  end

  if #failures > 0 then
    for _, failure in ipairs(failures) do
      io.stdout:write(("\n%s\n%s\n"):format(failure.name, failure.err))
    end
    error(("%d test(s) failed"):format(#failures))
  end
  io.stdout:write(("\n%d test(s) passed\n"):format(#M.cases))
end

return M
