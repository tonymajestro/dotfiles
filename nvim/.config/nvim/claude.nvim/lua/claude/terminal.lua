-- the interactive Claude Code session, running in a terminal
local config = require("claude.config")

local M = {}

-- milliseconds (a field so tests can shorten them): how long a just-started program's output must stay
-- unchanged before keys are sent to it, and how long after the terminal is shown again redraw_on_show
-- sends <C-l>
M.timing = { idle = 500, redraw = 150, poll = 500, reload = 1000 }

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

-- snacks window options for a position: "bottom", a split across the bottom of the editor, or "current",
-- in place of the current window's buffer
local function win_opts(position)
  return { position = position, height = config.options.terminal.height }
end

-- where the terminal is shown ("bottom" or "current"), or nil when it's hidden
local function shown_at(term)
  if term and term:buf_valid() and term:win_valid() and vim.api.nvim_win_get_buf(term.win) == term.buf then
    return term.opts.position
  end
end

-- detach the snacks terminals shown in win, the way Snacks.win:hide() does without closing the window:
-- otherwise snacks sees another buffer opening in "its" window, closes the window and reopens that buffer
-- in a new one
local function detach(win)
  for _, t in ipairs(Snacks.terminal.list()) do
    if t.win == win then
      if t.augroup then
        pcall(vim.api.nvim_del_augroup_by_id, t.augroup)
        t.augroup = nil
      end
      t.win, t.closed = nil, true
    end
  end
end

-- hide a shown terminal. A bottom split closes. A terminal filling a window can't be closed that way
-- (there may be no other window to fall back to), so that window switches back to the buffer the
-- terminal replaced. Detach first, the way Snacks.win:hide() does without closing the window: otherwise
-- snacks sees another buffer opening in "its" window, closes the window and reopens that buffer in a new one
local function hide(term)
  if term.opts.position ~= "current" then
    term:hide()
    return
  end
  local win = term.win
  detach(win)
  vim.api.nvim_win_call(win, function()
    local ret = vim.w.claude_return
    if ret and vim.api.nvim_buf_is_valid(ret.buf) then
      vim.cmd.buffer(ret.buf)
      if ret.view then
        vim.fn.winrestview(ret.view)
      end
    else
      local alt = vim.fn.bufnr("#")
      vim.cmd(alt > 0 and vim.fn.buflisted(alt) == 1 and ("buffer " .. alt) or "bprevious")
    end
  end)
end

-- show the terminal at position, or hide it if it's already there (a bottom split anywhere, or filling the
-- current window). Shown at the other position, it moves: the same session, never a second one
local function show_or_hide(cmd, position)
  local term = Snacks.terminal.get(cmd, { create = false })
  local at = shown_at(term)
  if at then
    if at == position and (position ~= "current" or term.win == vim.api.nvim_get_current_win()) then
      hide(term)
      return nil
    end
    hide(term)
  end
  if position == "current" then
    -- after hiding: hiding a bottom split may have moved the cursor to another window
    local cur = vim.api.nvim_get_current_buf()
    if vim.bo[cur].buftype == "terminal" then
      -- another terminal fills this window (e.g. a shell): take its place rather than letting snacks move
      -- Claude to a new window, and on close go back to the buffer that terminal replaced (the window's
      -- alternate buffer), not to the terminal
      detach(vim.api.nvim_get_current_win())
      local alt = vim.fn.bufnr("#")
      vim.w.claude_return = alt > 0 and vim.api.nvim_buf_is_valid(alt) and vim.bo[alt].buftype ~= "terminal"
          and { buf = alt }
        or nil
    else
      vim.w.claude_return = { buf = cur, view = vim.fn.winsaveview() }
    end
  end
  if term and term:buf_valid() then
    -- snacks opens the window from these options each time it's shown
    term.opts = vim.tbl_extend("force", term.opts, win_opts(position))
    term:show()
    return term, false
  end
  return Snacks.terminal.get(cmd, { win = win_opts(position) })
end

-- the highlight send_selection puts on the selected lines, until Claude has answered or the terminal is
-- toggled
local ns = vim.api.nvim_create_namespace("claude_selection")
local watcher ---@type uv.uv_timer_t?

--- remove the selection highlight, and stop watching for Claude's answer
function M.clear_selection()
  if watcher and not watcher:is_closing() then
    watcher:close()
  end
  watcher = nil
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    end
  end
end

-- highlight lines from..to of buf, until the session in term has gone busy (a prompt was sent) and back to
-- idle (it's answered), or until clear_selection(). Busy only counts once the session has been idle, so
-- a task already running when the selection was sent doesn't clear it when it finishes
local function highlight_selection(buf, from, to, term)
  M.clear_selection()
  for lnum = from, to do
    vim.api.nvim_buf_set_extmark(buf, ns, lnum - 1, 0, { line_hl_group = "ClaudeSelection", priority = 200 })
  end
  local session, ready, busy = require("claude.session"), false, false
  local term_buf = term.buf -- snacks clears term.buf when the terminal is deleted
  local timer = assert(vim.uv.new_timer())
  watcher = timer
  timer:start(M.timing.poll, M.timing.poll, vim.schedule_wrap(function()
    if timer:is_closing() then
      return
    end
    if not (term_buf and vim.api.nvim_buf_is_valid(term_buf)) then
      return M.clear_selection()
    end
    local status = (session.get(term_buf) or {}).status
    if status == "idle" then
      if busy then
        return M.clear_selection()
      end
      ready = true
    elseif status == "busy" and ready then
      busy = true
    end
  end))
end

-- terminal.reload: while the terminal's program runs, check open buffers for changes on disk, so files
-- Claude edits update on screen. Neovim checks on its own only when you enter a window or it regains
-- focus, which doesn't happen while you type in the terminal. 'autoread' reloads unmodified buffers; a
-- buffer with unsaved changes gets Neovim's usual prompt instead
local reloader ---@type uv.uv_timer_t?
local function watch_files(term)
  if reloader or not config.options.terminal.reload then
    return
  end
  local buf = term.buf
  local timer = assert(vim.uv.new_timer())
  reloader = timer
  timer:start(M.timing.reload, M.timing.reload, vim.schedule_wrap(function()
    if timer:is_closing() then
      return
    end
    if not (buf and vim.api.nvim_buf_is_valid(buf)) then
      timer:close()
      reloader = nil
      return
    end
    -- not while typing a command or in the command-line window, where a reload prompt would get in the way
    if vim.fn.mode() ~= "c" and vim.fn.getcmdwintype() == "" then
      vim.cmd("silent! checktime")
    end
  end))
end

--- hide the terminal wherever it's shown (bottom split or filling a window); does nothing when it's hidden
function M.close()
  M.clear_selection()
  local term = Snacks.terminal.get(M.cmd(), { create = false })
  if shown_at(term) then
    hide(term)
  end
end

--- show or hide the terminal
---@param call? { position?: "bottom"|"current" } position: for this call, instead of terminal.position
---@return snacks.win? terminal the terminal, when it was shown
---@return boolean? created whether it was just started
function M.toggle(call)
  M.clear_selection()
  local cmd = M.cmd()
  local opts = config.options.terminal
  local term, created
  if opts.toggle then
    term, created = opts.toggle(cmd)
  else
    term, created = show_or_hide(cmd, call and call.position or opts.position)
  end
  -- map terminal.close_keys in the terminal's buffer each time it's shown: snacks sets its own buffer
  -- keymaps on every show (including <Esc> in terminal mode), which would replace them
  if term and term.buf and vim.api.nvim_buf_is_valid(term.buf) then
    watch_files(term)
  end
  if term and term.buf and vim.api.nvim_buf_is_valid(term.buf) and vim.api.nvim_get_current_buf() == term.buf then
    for _, key in ipairs(config.options.terminal.close_keys or {}) do
      vim.keymap.set({ "t", "n" }, key, M.close, { buffer = term.buf, desc = "Close Claude Code" })
    end
    -- shown again after being hidden: Claude Code's classic renderer answers the focus events Neovim sends
    -- (lost on hide, gained on show) by drawing its prompt a line below its cursor, so what you type lands
    -- on the line above. <C-l> makes it redraw, keeping what was typed. Sent once the focus event is in
    if not created and config.options.terminal.redraw_on_show then
      local buf = term.buf
      vim.defer_fn(function()
        if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].channel > 0 then
          pcall(vim.api.nvim_chan_send, vim.bo[buf].channel, "\12")
        end
      end, M.timing.redraw)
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

--- a reference Claude Code understands, e.g. "@lua/foo.lua#L10-20"
function M.reference(file, from, to)
  return ("@%s#L%d%s"):format(vim.fn.fnamemodify(file, ":."), from, to > from and ("-" .. to) or "")
end

--- open the terminal and type a reference to the selected lines into Claude's prompt
---@param call? { position?: "bottom"|"current" } see toggle()
function M.send_selection(call)
  local file = vim.api.nvim_buf_get_name(0)
  local from, to = vim.fn.line("v"), vim.fn.line(".")
  if from > to then
    from, to = to, from
  end
  vim.cmd.normal({ "\27", bang = true }) -- leave visual mode
  if file == "" or vim.bo.buftype ~= "" then
    M.toggle(call) -- nothing to reference: just open the terminal
    return
  end

  local buf = vim.api.nvim_get_current_buf()
  local ref = M.reference(file, from, to) .. " "
  local term, created = M.toggle(call)
  if not term then
    return
  end
  if config.options.terminal.highlight_selection then
    highlight_selection(buf, from, to, term)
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
