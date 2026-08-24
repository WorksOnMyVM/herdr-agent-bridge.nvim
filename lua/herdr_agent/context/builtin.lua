local Config = require("herdr_agent.config")
local Compat = require("herdr_agent.compat")

local M = {
  name = "builtin",
}

local function normalize_indent(lines)
  local indent
  for _, line in ipairs(lines) do
    if line:find("%S") then
      local width = #(line:match("^%s*") or "")
      indent = indent and math.min(indent, width) or width
    end
  end

  if not indent or indent == 0 then
    return lines
  end
  return vim.tbl_map(function(line)
    return line:sub(math.min(indent, #line) + 1)
  end, lines)
end

local function current_selection()
  local mode = vim.fn.mode()
  if mode ~= "v" and mode ~= "V" and mode ~= "\22" then
    return nil, nil
  end

  local first = vim.fn.getpos("v")
  local last = vim.fn.getpos(".")
  local ok, lines = pcall(vim.fn.getregion, first, last, { type = mode })
  if not ok or type(lines) ~= "table" or #lines == 0 then
    return nil, nil
  end

  local from = { first[2], math.max(first[3] - 1, 0) }
  local to = { last[2], math.max(last[3] - 1, 0) }
  if from[1] > to[1] or (from[1] == to[1] and from[2] > to[2]) then
    from, to = to, from
  end

  return {
    from = from,
    to = to,
    kind = mode == "V" and "line" or (mode == "\22" and "block" or "char"),
  },
    table.concat(normalize_indent(lines), "\n")
end

local function current_context()
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  local cursor = vim.api.nvim_win_get_cursor(win)
  local range, selected = current_selection()
  return {
    win = win,
    buf = buf,
    cwd = vim.fs.normalize(vim.fn.getcwd(win)),
    row = cursor[1],
    col = cursor[2] + 1,
    range = range,
    selection = selected,
  }
end

local function file_name(ctx)
  local absolute = vim.api.nvim_buf_get_name(ctx.buf)
  if absolute == "" or not vim.tbl_contains({ "", "help" }, vim.bo[ctx.buf].buftype) then
    return nil
  end

  local ok, relative = pcall(Compat.relpath, ctx.cwd, absolute)
  if ok and relative and relative ~= "" and relative ~= "." then
    return relative
  end
  return absolute
end

local function location(ctx, kind)
  local name = file_name(ctx)
  if not name then
    return nil
  end
  if kind == "file" then
    return "@" .. name
  end

  local from = ctx.range and ctx.range.from or { ctx.row, ctx.col - 1 }
  local to = ctx.range and ctx.range.to or nil
  if kind == "line" then
    if to and from[1] ~= to[1] then
      return ("@%s :L%d-L%d"):format(name, from[1], to[1])
    end
    return ("@%s :L%d"):format(name, from[1])
  end
  if ctx.range and ctx.range.kind == "line" then
    if to and from[1] ~= to[1] then
      return ("@%s :L%d-L%d"):format(name, from[1], to[1])
    end
    return ("@%s :L%d"):format(name, from[1])
  end
  if to and from[1] == to[1] and from[2] ~= to[2] then
    return ("@%s :L%d:C%d-C%d"):format(name, from[1], from[2] + 1, to[2] + 1)
  end
  if to and from[1] ~= to[1] then
    return ("@%s :L%d:C%d-L%d:C%d"):format(name, from[1], from[2] + 1, to[1], to[2] + 1)
  end
  return ("@%s :L%d:C%d"):format(name, from[1], from[2] + 1)
end

local function is_file(ctx)
  local name = vim.api.nvim_buf_get_name(ctx.buf)
  return vim.bo[ctx.buf].buflisted
    and vim.tbl_contains({ "", "help" }, vim.bo[ctx.buf].buftype)
    and vim.fn.filereadable(name) == 1
end

local function diagnostic_location(ctx, diagnostic)
  local buf = diagnostic.bufnr or ctx.buf
  local absolute = vim.api.nvim_buf_get_name(buf)
  local name = absolute
  local ok, relative = pcall(Compat.relpath, ctx.cwd, absolute)
  if ok and relative and relative ~= "" and relative ~= "." then
    name = relative
  end
  return ("@%s :L%d:C%d"):format(name, (diagnostic.lnum or 0) + 1, (diagnostic.col or 0) + 1)
end

local function diagnostics(ctx, all)
  local items
  if all then
    items = vim.diagnostic.get()
  else
    items = vim.diagnostic.get(ctx.buf)
  end
  if #items == 0 then
    return nil
  end

  table.sort(items, function(a, b)
    if a.bufnr ~= b.bufnr then
      return (a.bufnr or 0) < (b.bufnr or 0)
    end
    if a.lnum ~= b.lnum then
      return (a.lnum or 0) < (b.lnum or 0)
    end
    return (a.col or 0) < (b.col or 0)
  end)

  return table.concat(
    vim.tbl_map(function(item)
      local severity = item.severity and vim.diagnostic.severity[item.severity] or "UNKNOWN"
      local message = (item.message or ""):gsub("\n", " ")
      return ("[%s] %s %s"):format(severity, message, diagnostic_location(ctx, item))
    end, items),
    "\n"
  )
end

local function buffers(ctx)
  local ret = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and vim.bo[buf].buftype == "" then
      local name = file_name({ buf = buf, cwd = ctx.cwd })
      if name then
        ret[#ret + 1] = "- @" .. name
      end
    end
  end
  return #ret > 0 and table.concat(ret, "\n") or nil
end

local function quickfix(ctx)
  local qf = vim.fn.getqflist({ title = 1, items = 1 })
  local items = qf.items or {}
  if #items == 0 then
    return nil
  end

  local ret = {}
  if qf.title and qf.title ~= "" then
    ret[#ret + 1] = qf.title
  end
  for _, item in ipairs(items) do
    local name = item.filename
    if (not name or name == "") and item.bufnr and item.bufnr > 0 then
      name = vim.api.nvim_buf_get_name(item.bufnr)
    end
    if name and name ~= "" then
      local ok, relative = pcall(Compat.relpath, ctx.cwd, name)
      if ok and relative and relative ~= "" and relative ~= "." then
        name = relative
      end
    else
      name = "[No Name]"
    end
    ret[#ret + 1] = ("- %s @%s :L%d:C%d"):format((item.text or ""):gsub("\n", " "), name, item.lnum or 1, item.col or 1)
  end
  return table.concat(ret, "\n")
end

local function resolve(ctx, name)
  if name == "file" then
    return location(ctx, "file")
  elseif name == "position" then
    return location(ctx, "position")
  elseif name == "line" then
    return location(ctx, "line")
  elseif name == "selection" then
    return ctx.selection
  elseif name == "this" then
    return is_file(ctx) and location(ctx, "position") or nil
  elseif name == "buffers" then
    return buffers(ctx)
  elseif name == "diagnostics" then
    return diagnostics(ctx, false)
  elseif name == "diagnostics_all" then
    return diagnostics(ctx, true)
  elseif name == "quickfix" then
    return quickfix(ctx)
  end
  return nil
end

local function resolve_alternatives(ctx, expression)
  for name in expression:gmatch("[^|]+") do
    local value = resolve(ctx, vim.trim(name))
    if value and value ~= "" then
      return value
    end
  end
  return nil
end

function M.render(template)
  if type(template) ~= "string" then
    return nil, "context template must be a string"
  end

  local ctx = current_context()
  if template:find("{this}", 1, true) and not is_file(ctx) then
    if not ctx.selection then
      return nil, "no context available for {this}"
    end
    template = template:gsub("{this}", "this") .. "\n\n" .. ctx.selection
  end
  local ret = {}
  local cursor = 1
  while true do
    local first, last, expression = template:find("{([^{}]+)}", cursor)
    if not first then
      ret[#ret + 1] = template:sub(cursor)
      break
    end
    ret[#ret + 1] = template:sub(cursor, first - 1)
    local value = resolve_alternatives(ctx, expression)
    if not value then
      return nil, ("no context available for {%s}"):format(expression)
    end
    ret[#ret + 1] = value
    cursor = last + 1
  end
  return table.concat(ret)
end

function M.select_prompt(callback)
  local prompts = Config.get().prompts
  local names = vim.tbl_keys(prompts)
  table.sort(names)

  local choices = {}
  for _, name in ipairs(names) do
    local template = prompts[name]
    if type(template) == "string" then
      local text = M.render(template)
      if text and text ~= "" then
        choices[#choices + 1] = {
          name = name,
          template = template,
          text = text,
        }
      end
    end
  end

  if #choices == 0 then
    callback(nil)
    return
  end

  vim.ui.select(choices, {
    prompt = "Select a prompt",
    format_item = function(choice)
      return ("[%s] %s"):format(choice.name, choice.template:gsub("\n", " "))
    end,
  }, function(choice)
    callback(choice and choice.text or nil)
  end)
end

return M
