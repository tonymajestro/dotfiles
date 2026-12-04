local terminal = require("config.terminal")

local M = {}

-- continue the most recent conversation in this directory; start a new one if there is none to continue.
-- The classic renderer (tui = "default") overrides a "fullscreen" user setting here only: fullscreen draws
-- on the alternate screen and keeps its own scrollback, so the terminal buffer would hold just the current
-- screen and <C-u>, search and yank couldn't reach earlier output
local SETTINGS = [[--settings '{"tui":"default"}']]
local CMD = ("claude %s --continue || claude %s"):format(SETTINGS, SETTINGS)

-- toggle the Claude Code terminal
function M.toggle()
  terminal.toggle(CMD)
end

-- Claude Code writes each running session to ~/.claude/sessions/<pid>.json: its "name" (what /rename
-- sets) and "status"
local sessions_dir = vim.fn.expand("~/.claude/sessions/")

local function read_session(pid)
  local fd = pid and io.open(sessions_dir .. pid .. ".json", "r")
  if not fd then
    return nil
  end
  local ok, data = pcall(vim.json.decode, fd:read("*a"))
  fd:close()
  return ok and type(data) == "table" and data or nil
end

--- the session of the Claude Code process running in a terminal buffer, or nil when unknown.
--- the terminal's job is a shell ("claude ... || claude ..."), so claude is usually its child
---@param buf? integer terminal buffer, default the current one
function M.session(buf)
  local b = vim.b[buf or 0]
  local session = read_session(b.claude_pid)
  if session then
    return session
  end
  -- look the process up again, at most every 2 seconds (claude may still be starting, or was restarted)
  local now = vim.uv.now()
  if b.claude_pid_checked and now - b.claude_pid_checked < 2000 then
    return nil
  end
  b.claude_pid_checked = now
  local job = b.terminal_job_pid
  if not job then
    return nil
  end
  local pids = { job }
  for _, line in ipairs(vim.fn.systemlist({ "ps", "-A", "-o", "pid=,ppid=" })) do
    local pid, ppid = line:match("(%d+)%s+(%d+)")
    if tonumber(ppid) == job then
      pids[#pids + 1] = tonumber(pid)
    end
  end
  for _, pid in ipairs(pids) do
    session = read_session(pid)
    if session then
      b.claude_pid = pid
      return session
    end
  end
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

-- a reference Claude Code understands, e.g. "@lua/foo.lua#L10-20"
local function reference(file, from, to)
  return ("@%s#L%d%s"):format(vim.fn.fnamemodify(file, ":."), from, to > from and ("-" .. to) or "")
end

-- open Claude Code and type a reference to the selected lines into its prompt, e.g. "@lua/foo.lua#L10-20 "
function M.send_selection()
  local file = vim.api.nvim_buf_get_name(0)
  local from, to = vim.fn.line("v"), vim.fn.line(".")
  if from > to then
    from, to = to, from
  end
  vim.cmd.normal({ "\27", bang = true }) -- leave visual mode
  if file == "" or vim.bo.buftype ~= "" then
    terminal.toggle(CMD) -- nothing to reference: just open Claude Code
    return
  end

  local ref = reference(file, from, to) .. " "
  local term, created = terminal.toggle(CMD)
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

-- <leader>cc runs its own short-lived Claude Code process on a fast model, separate from the main
-- session: it starts in a few seconds and can only read and edit files, so it never stops to ask
-- permission. --strict-mcp-config and --disable-slash-commands skip loading MCP servers and skills
local EDIT_CMD = {
  "claude", "-p",
  "--model", "haiku",
  "--tools", "Read,Edit",
  "--permission-mode", "acceptEdits",
  "--no-session-persistence",
  "--strict-mcp-config",
  "--disable-slash-commands",
}

local EDIT_PROMPT = [[In %s, lines %s: %s

Read the file, then make the change with the Edit tool. Change other parts of the file only if the
request needs it. Reply with one short line saying what you changed.]]

-- ask Claude to change the current line (normal mode) or the selected lines (visual mode) without
-- switching to its terminal. The file is saved first, since Claude reads it from disk, and reloads
-- when Claude is done
function M.edit()
  local from, to = vim.fn.line("."), vim.fn.line(".")
  local visual = vim.fn.mode():match("^[vV\22]") ~= nil
  if visual then
    -- the start of the selection: whichever end comes first
    local v, cur = vim.fn.getpos("v"), vim.fn.getpos(".")
    local first = (v[2] < cur[2] or (v[2] == cur[2] and v[3] <= cur[3])) and v or cur
    from = math.min(v[2], cur[2])
    to = math.max(v[2], cur[2])
    vim.cmd.normal({ "\27", bang = true }) -- leave visual mode
    -- the input opens just above the cursor (snacks' input style), so put the cursor on the first
    -- selected line to open it above the selection rather than above wherever the selection ended
    vim.api.nvim_win_set_cursor(0, { first[2], math.max(first[3] - 1, 0) })
  end
  local buf = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" or vim.bo[buf].buftype ~= "" then
    vim.notify("Open a file to ask Claude to change it", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  -- run Claude from the file's repository (or its folder) so the path stays short and inside its workspace
  local cwd = vim.fs.root(file, ".git") or vim.fs.dirname(file)
  local path = vim.fs.relpath(cwd, file) or file
  local lines = to > from and (from .. "-" .. to) or tostring(from)

  -- the input style opens above the cursor (relative = "cursor", col = -1); shift it left by the
  -- cursor's distance from the start of the text so it lines up with the beginning of the line
  local textoff = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1].textoff
  local col = -(vim.fn.wincol() - 1 - textoff) - 1

  -- make room for the input: blank virtual lines above the cursor line, as many as the input is tall
  -- (1 line + top and bottom border), so it doesn't cover the code. The view scrolls to match, so the
  -- line being changed stays where it was on screen and the code above it moves up instead
  local ns = vim.api.nvim_create_namespace("claude_edit_input")
  local win = vim.api.nvim_get_current_win()
  local lnum = vim.fn.line(".")
  local view = vim.fn.winsaveview()
  local row = vim.fn.winline() -- the cursor line's screen row in the window
  -- scrolloff (a quarter of the window, see options.lua) would move the cursor while scrolling below
  -- or on the next redraw; turn it off for this window while the input is open
  local scrolloff = vim.api.nvim_get_option_value("scrolloff", { win = win, scope = "local" })
  vim.wo[win].scrolloff = 0
  local blank = {}
  for i = 1, 3 do
    blank[i] = { { "", "" } }
  end
  vim.api.nvim_buf_set_extmark(buf, ns, lnum - 1, 0, { virt_lines = blank, virt_lines_above = true })
  -- above the first line the blank lines only show as "filler" (topfill)
  if lnum == 1 then
    vim.fn.winrestview({ topline = 1, topfill = 3 })
  end
  -- scroll until the cursor line is back on its row. Near the top of the window it can't stay put:
  -- it ends up on row 4, the first row with room for the input above it
  local target = math.max(row, 4)
  for _ = 1, 10 do
    local info = vim.fn.winsaveview()
    if vim.fn.winline() <= target or (info.topline >= lnum and (info.topfill or 0) == 0) then
      break
    end
    vim.cmd("normal! \5") -- <C-e>: scroll the view down one line
  end
  local function clear()
    if vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    end
    -- put the view back the way it was before the blank lines went in
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf then
      vim.api.nvim_win_call(win, function()
        vim.fn.winrestview({ topline = view.topline, topfill = view.topfill })
      end)
      vim.api.nvim_set_option_value("scrolloff", scrolloff, { win = win, scope = "local" })
    end
  end
  -- mark the lines being changed (the selection, or the current line in normal mode) in their own
  -- color (the input box's teal, tinted into the background) until the input is cancelled or Claude is done with them.
  -- leaving visual mode drops the selection highlight, so this also keeps a selection visible
  local unhighlight
  do
    -- the input box's border color (snacks links it to DiagnosticInfo: catppuccin's sky, a light teal)
    local ok, bg = pcall(function()
      local c = require("catppuccin.palettes").get_palette()
      local fg = vim.api.nvim_get_hl(0, { name = "DiagnosticInfo", link = false }).fg
      local teal = fg and ("#%06x"):format(fg) or c.sky
      return require("catppuccin.utils.colors").blend(teal, c.base, 0.25)
    end)
    vim.api.nvim_set_hl(0, "ClaudeSelection", ok and { bg = bg } or { link = "DiffChange" })
    local sel_ns = vim.api.nvim_create_namespace("claude_edit_selection")
    local ids = {}
    for l = from, to do
      ids[#ids + 1] = vim.api.nvim_buf_set_extmark(buf, sel_ns, l - 1, 0, {
        line_hl_group = "ClaudeSelection",
        priority = 200, -- above cursorline and treesitter
      })
    end
    unhighlight = function()
      for _, id in ipairs(ids) do
        pcall(vim.api.nvim_buf_del_extmark, buf, sel_ns, id)
      end
      ids = {}
    end
  end

  vim.cmd.redraw() -- the input is placed relative to the cursor's screen row, which the blank lines moved

  local submitted = false
  -- start wide: from the beginning of the line toward the window's right edge, up to 100 columns
  -- (the input style is 40; snacks still grows it as the text gets longer)
  local width = math.max(math.min(100, vim.api.nvim_win_get_width(win) - textoff - 4), 40)
  local input = Snacks.input({ prompt = "claude", win = { col = col, width = width } }, function(msg)
    clear()
    if not msg or vim.trim(msg) == "" then
      unhighlight()
      return
    end
    submitted = true
    if vim.bo[buf].modified then
      vim.api.nvim_buf_call(buf, function()
        vim.cmd("silent update")
      end)
    end
    local cmd = vim.list_extend(vim.deepcopy(EDIT_CMD), { EDIT_PROMPT:format(path, lines, msg) })
    vim.system(cmd, { cwd = cwd, text = true }, vim.schedule_wrap(function(res)
      unhighlight() -- before the reload, which replaces the lines the highlight is on
      vim.cmd.checktime()
      local out = vim.trim(res.stdout or "")
      -- no message on success: the highlight clearing and the file reloading show it's done
      if res.code ~= 0 then
        local err = vim.trim(res.stderr or "")
        vim.notify("Claude failed: " .. (err ~= "" and err or out), vim.log.levels.WARN, { title = "Claude" })
      end
    end))
  end)
  -- also clean up if the input closes some other way (without calling back)
  if input and input.win then
    vim.api.nvim_create_autocmd("WinClosed", {
      pattern = tostring(input.win),
      once = true,
      callback = function()
        clear()
        vim.schedule(function()
          if not submitted then
            unhighlight()
          end
        end)
      end,
    })
  end
end

return M
