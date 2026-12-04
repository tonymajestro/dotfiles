-- the interactive Claude Code session, running in a terminal
local config = require("claude.config")

local M = {}

--- the shell command that starts the session
---@return string
function M.cmd()
  local opts = config.options.terminal
  local args = vim.tbl_map(vim.fn.shellescape, opts.args or {})
  local base = vim.trim(opts.cmd .. " " .. table.concat(args, " "))
  -- --continue fails when there's no conversation to continue: start a new one then
  return opts.continue and ("%s --continue || %s"):format(base, base) or base
end

--- show or hide the terminal
---@return snacks.win? terminal the terminal, when it was shown
---@return boolean? created whether it was just started
function M.toggle()
  local cmd = M.cmd()
  local toggle = config.options.terminal.toggle
  if toggle then
    return toggle(cmd)
  end
  local term, created = Snacks.terminal.get(cmd)
  if term and not created then
    term:toggle()
  end
  return term, created
end

--- whether a buffer is the Claude Code terminal (its name is "term://<cwd>//<pid>:<cmd> ...")
---@param buf? integer default the current buffer
function M.is_terminal(buf)
  buf = buf or 0
  return vim.bo[buf].buftype == "terminal"
    and vim.api.nvim_buf_get_name(buf):match("//%d+:" .. vim.pesc(config.options.terminal.cmd)) ~= nil
end

-- run fn once the terminal's output has settled, so keys sent to a just-started program aren't lost
local function when_idle(buf, fn)
  local timer = assert(vim.uv.new_timer())
  local tick, idle, waited = -1, 0, 0
  timer:start(100, 100, vim.schedule_wrap(function()
    if timer:is_closing() then
      return
    end
    waited = waited + 100
    local t = vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_get_changedtick(buf) or tick
    idle = t == tick and idle + 100 or 0
    tick = t
    if idle >= 500 or waited >= 15000 or not vim.api.nvim_buf_is_valid(buf) then
      timer:close()
      if vim.api.nvim_buf_is_valid(buf) then
        fn()
      end
    end
  end))
end

--- a reference Claude Code understands, e.g. "@lua/foo.lua#L10-20"
function M.reference(file, from, to)
  return ("@%s#L%d%s"):format(vim.fn.fnamemodify(file, ":."), from, to > from and ("-" .. to) or "")
end

--- open the terminal and type a reference to the selected lines into Claude's prompt
function M.send_selection()
  local file = vim.api.nvim_buf_get_name(0)
  local from, to = vim.fn.line("v"), vim.fn.line(".")
  if from > to then
    from, to = to, from
  end
  vim.cmd.normal({ "\27", bang = true }) -- leave visual mode
  if file == "" or vim.bo.buftype ~= "" then
    M.toggle() -- nothing to reference: just open the terminal
    return
  end

  local ref = M.reference(file, from, to) .. " "
  local term, created = M.toggle()
  if not term then
    return
  end
  local function send()
    vim.api.nvim_chan_send(vim.bo[term.buf].channel, ref)
  end
  if created then
    when_idle(term.buf, send)
  else
    send()
  end
end

return M
