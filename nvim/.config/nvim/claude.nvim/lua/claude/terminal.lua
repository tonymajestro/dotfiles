-- the interactive Claude Code session, running in a terminal
local config = require("claude.config")

local M = {}

-- milliseconds: how long a just-started program's output must stay unchanged before keys are sent to
-- it, and how long after typed text enter follows (a field so tests can shorten them)
M.timing = { idle = 500, enter = 200 }

--- the shell command that starts the session
---@return string
function M.cmd()
  local opts = config.options.terminal
  local args = vim.list_extend({}, opts.args or {})
  if opts.permission_mode then
    vim.list_extend(args, { "--permission-mode", opts.permission_mode })
  end
  args = vim.tbl_map(vim.fn.shellescape, args)
  local base = vim.trim(opts.cmd .. " " .. table.concat(args, " "))
  -- --continue fails when there's no conversation to continue: start a new one then
  return opts.continue and ("%s --continue || %s"):format(base, base) or base
end

-- position = "bottom": a snacks split, which toggles on its own
local function toggle_bottom(cmd)
  local term, created = Snacks.terminal.get(cmd, { win = { position = "bottom", height = config.options.terminal.height } })
  if term and not created then
    term:toggle()
  end
  return term, created
end

-- position = "current": snacks can't hide a terminal that fills the current window (there's no other
-- window to fall back to), so closing switches the window back to the buffer the terminal replaced.
-- detach first, the way Snacks.win:hide() does without closing the window: otherwise snacks sees
-- another buffer opening in "its" window, closes the window and reopens that buffer in a new one
local function toggle_current(cmd)
  local term = Snacks.terminal.get(cmd, { create = false })
  if term and term:buf_valid() and term.buf == vim.api.nvim_get_current_buf() then
    if term.augroup then
      pcall(vim.api.nvim_del_augroup_by_id, term.augroup)
      term.augroup = nil
    end
    term.win, term.closed = nil, true
    local ret = vim.w.claude_return
    if ret and vim.api.nvim_buf_is_valid(ret.buf) then
      vim.cmd.buffer(ret.buf)
      vim.fn.winrestview(ret.view)
    else
      local alt = vim.fn.bufnr("#")
      vim.cmd(alt > 0 and vim.fn.buflisted(alt) == 1 and ("buffer " .. alt) or "bprevious")
    end
    return nil
  end
  vim.w.claude_return = { buf = vim.api.nvim_get_current_buf(), view = vim.fn.winsaveview() }
  local created
  term, created = Snacks.terminal.get(cmd, { win = { position = "current" } })
  if term and not created then
    term:show()
  end
  return term, created
end

--- show or hide the terminal
---@return snacks.win? terminal the terminal, when it was shown
---@return boolean? created whether it was just started
function M.toggle()
  local cmd = M.cmd()
  local opts = config.options.terminal
  local term, created
  if opts.toggle then
    term, created = opts.toggle(cmd)
  elseif opts.position == "current" then
    term, created = toggle_current(cmd)
  else
    term, created = toggle_bottom(cmd)
  end
  -- map terminal.close_keys in the terminal's buffer each time it's shown: snacks sets its own buffer
  -- keymaps on every show (including <Esc> in terminal mode), which would replace them
  if term and term.buf and vim.api.nvim_buf_is_valid(term.buf) and vim.api.nvim_get_current_buf() == term.buf then
    for _, key in ipairs(config.options.terminal.close_keys or {}) do
      vim.keymap.set({ "t", "n" }, key, M.toggle, { buffer = term.buf, desc = "Close Claude Code" })
    end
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
    if idle >= M.timing.idle or waited >= 15000 or not vim.api.nvim_buf_is_valid(buf) then
      timer:close()
      if vim.api.nvim_buf_is_valid(buf) then
        fn()
      end
    end
  end))
end

--- the running terminal, or nil
---@return snacks.win?
function M.get()
  local term = Snacks.terminal.get(M.cmd(), { create = false })
  return term and term:buf_valid() and term or nil
end

--- call fn(term) with the running terminal, starting it if needed. A terminal that has to be started
--- is shown (snacks always shows a terminal it starts) and hidden again at once; fn runs when the
--- program is ready for input
---@param fn fun(term: snacks.win)
function M.ensure(fn)
  local term = M.get()
  if term then
    return fn(term)
  end
  term = M.toggle()
  if not term then
    return
  end
  if vim.api.nvim_get_current_buf() == term.buf then
    M.toggle()
  end
  when_idle(term.buf, function()
    fn(term)
  end)
end

--- type a line into the terminal and press enter. Enter goes separately, a moment later: arriving
--- with the text, Claude Code would take it as part of a paste rather than a submit
function M.send_line(term, text)
  local chan = vim.bo[term.buf].channel
  vim.api.nvim_chan_send(chan, text)
  vim.defer_fn(function()
    if vim.api.nvim_buf_is_valid(term.buf) then
      vim.api.nvim_chan_send(chan, "\r")
    end
  end, M.timing.enter)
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
