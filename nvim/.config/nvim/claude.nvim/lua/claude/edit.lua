-- ask Claude to change lines without leaving the file. Depending on edit.mode, a short-lived Claude
-- Code process on a fast model makes the change ("oneshot"), or the interactive session has a subagent
-- make it ("session"); the file reloads when it's done
local config = require("claude.config")

local M = {}

local ns_space = vim.api.nvim_create_namespace("claude_edit_space")
local ns_lines = vim.api.nvim_create_namespace("claude_edit_lines")

-- mix two "#rrggbb" colors: alpha of fg over bg
local function blend(fg, bg, alpha)
  local function channel(hex, i)
    return tonumber(hex:sub(i, i + 1), 16)
  end
  local out = {}
  for _, i in ipairs({ 2, 4, 6 }) do
    out[#out + 1] = math.floor(alpha * channel(fg, i) + (1 - alpha) * channel(bg, i) + 0.5)
  end
  return ("#%02x%02x%02x"):format(unpack(out))
end

local function color(group, attr)
  local value = vim.api.nvim_get_hl(0, { name = group, link = false })[attr]
  return value and ("#%06x"):format(value)
end

--- ClaudeEditLines, the highlight on lines being changed: the input's border color (snacks links it
--- to DiagnosticInfo) tinted into the background. defined as a default, so a colorscheme or user
--- config can set its own
function M.define_highlight()
  local fg, bg = color("DiagnosticInfo", "fg"), color("Normal", "bg")
  local hl = (fg and bg) and { bg = blend(fg, bg, 0.25) } or { link = "Visual" }
  hl.default = true
  vim.api.nvim_set_hl(0, "ClaudeEditLines", hl)
end

-- the lines to change: the selection in visual mode (leaving visual mode and putting the cursor at
-- the selection's start, so the input opens above it), otherwise the current line
local function target_lines()
  local line = vim.fn.line(".")
  if not vim.fn.mode():match("^[vV\22]") then
    return line, line
  end
  local v, cur = vim.fn.getpos("v"), vim.fn.getpos(".")
  local first = (v[2] < cur[2] or (v[2] == cur[2] and v[3] <= cur[3])) and v or cur
  vim.cmd.normal({ "\27", bang = true })
  vim.api.nvim_win_set_cursor(0, { first[2], math.max(first[3] - 1, 0) })
  return math.min(v[2], cur[2]), math.max(v[2], cur[2])
end

-- open blank virtual lines above the cursor line for the input to sit in, without moving that line
-- on screen: the view scrolls by the same amount, so the code above moves up instead.
-- returns a function that removes them and restores the view
local function make_space(buf, win, rows)
  local lnum = vim.fn.line(".")
  local view = vim.fn.winsaveview()
  local row = vim.fn.winline()
  -- scrolloff would move the cursor while scrolling or on the next redraw; off while the input is open
  local scrolloff = vim.api.nvim_get_option_value("scrolloff", { win = win, scope = "local" })
  vim.wo[win].scrolloff = 0

  local blank = {}
  for i = 1, rows do
    blank[i] = { { "", "" } }
  end
  vim.api.nvim_buf_set_extmark(buf, ns_space, lnum - 1, 0, { virt_lines = blank, virt_lines_above = true })
  if lnum == 1 then
    vim.fn.winrestview({ topline = 1, topfill = rows }) -- above line 1 they only show as filler
  end
  -- scroll until the line is back on its row; near the top of the window it moves down just enough
  local target = math.max(row, rows + 1)
  for _ = 1, 10 do
    local info = vim.fn.winsaveview()
    if vim.fn.winline() <= target or (info.topline >= lnum and (info.topfill or 0) == 0) then
      break
    end
    vim.cmd("normal! \5") -- <C-e>
  end

  return function()
    if vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_clear_namespace(buf, ns_space, 0, -1)
    end
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf then
      vim.api.nvim_win_call(win, function()
        vim.fn.winrestview({ topline = view.topline, topfill = view.topfill })
      end)
      vim.api.nvim_set_option_value("scrolloff", scrolloff, { win = win, scope = "local" })
    end
  end
end

-- highlight lines from..to; returns a function that removes the highlight
local function highlight(buf, from, to)
  if not config.options.edit.highlight then
    return function() end
  end
  local ids = {}
  for l = from, to do
    ids[#ids + 1] = vim.api.nvim_buf_set_extmark(buf, ns_lines, l - 1, 0, {
      line_hl_group = "ClaudeEditLines",
      priority = 200, -- above cursorline and treesitter
    })
  end
  return function()
    for _, id in ipairs(ids) do
      pcall(vim.api.nvim_buf_del_extmark, buf, ns_lines, id)
    end
    ids = {}
  end
end

-- run Claude on the request; calls done() before reloading the file
local function run(cwd, path, lines, request, done)
  local opts = config.options.edit
  local cmd = { config.options.terminal.cmd, "-p", "--model", opts.model, "--tools", opts.tools,
    "--permission-mode", "acceptEdits" }
  vim.list_extend(cmd, opts.args or {})
  cmd[#cmd + 1] = opts.prompt:format(path, lines, request)
  vim.system(cmd, { cwd = cwd, text = true }, vim.schedule_wrap(function(res)
    done()
    vim.cmd.checktime()
    -- quiet on success: the highlight clearing and the file reloading show it's done
    if res.code ~= 0 then
      local err = vim.trim(res.stderr or "")
      vim.notify("Claude failed: " .. (err ~= "" and err or vim.trim(res.stdout or "")), vim.log.levels.WARN,
        { title = "Claude" })
    end
  end))
end

local function fail(msg)
  vim.notify(msg, vim.log.levels.ERROR, { title = "Claude" })
end

local FAILED = "NVIM_EDIT_FAILED"
local count = 0

-- edit.mode = "session": type the request into the terminal's session and watch the session's status
-- until it's answered. calls done() before reloading the file
local function run_session(file, lines, request, done)
  local opts = config.options.edit
  local terminal, session = require("claude.terminal"), require("claude.session")
  count = count + 1
  -- unique across Neovim restarts too: --continue brings back earlier conversations
  local tag = ("[nvim-edit %x%d]"):format(os.time(), count)
  local path = vim.fs.relpath(vim.fn.getcwd(), file) or file
  local text = (tag .. " " .. opts.session_prompt:format(path, lines, request, opts.model)):gsub("[\r\n]+", " ")

  terminal.ensure(function(term)
    terminal.send_line(term, text)
    local started, busy, idle_since = vim.uv.now(), false, nil
    local timer = assert(vim.uv.new_timer())
    local function finish(err)
      timer:close()
      done()
      vim.cmd.checktime()
      if err then
        fail(err)
      end
    end
    timer:start(100, 150, vim.schedule_wrap(function()
      if timer:is_closing() then
        return
      end
      if not vim.api.nvim_buf_is_valid(term.buf) then
        return finish("Claude failed: the Claude Code terminal closed")
      end
      local s = session.get(term.buf)
      if s and s.status == "waiting" then
        -- a question or permission prompt nobody can see: dismiss it, so the session isn't left stuck
        vim.api.nvim_chan_send(vim.bo[term.buf].channel, "\27")
        local what = type(s.waitingFor) == "string" and (" (" .. s.waitingFor .. ")") or ""
        return finish("Claude failed: it stopped to ask for input or permission" .. what
          .. ". Open the terminal to make this change there")
      end
      busy = busy or (s and s.status == "busy") or false
      if s and s.status == "idle" then
        local reply = session.reply(s, tag)
        if reply then
          local reason = reply:match(FAILED .. ":?%s*(.*)")
          return finish(reason and ("Claude failed: " .. vim.trim(reason)) or nil)
        end
        -- answered but the reply isn't in the transcript: finish anyway once the session's been idle a while
        idle_since = idle_since or vim.uv.now()
        if busy and vim.uv.now() - idle_since > 3000 then
          return finish()
        end
      else
        idle_since = nil
      end
      if vim.uv.now() - started > opts.timeout * 1000 then
        finish("Claude failed: no answer after " .. opts.timeout .. " seconds")
      end
    end))
  end)
end

--- ask Claude to change the current line (normal mode) or the selected lines (visual mode). An input
--- opens above them; the file is saved first, since Claude reads it from disk
function M.edit()
  local from, to = target_lines()
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" or vim.bo[buf].buftype ~= "" then
    vim.notify("Open a file to ask Claude to change it", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  -- run Claude from the file's repository (or its folder) so the path stays short and inside its workspace
  local cwd = vim.fs.root(file, ".git") or vim.fs.dirname(file)
  local path = vim.fs.relpath(cwd, file) or file
  local lines = to > from and (from .. "-" .. to) or tostring(from)
  local input_opts = config.options.edit.input

  local win_opts, remove_space
  if input_opts.position == "bottom" then
    -- across the screen, its bottom border just above the status line and command line
    local below = vim.o.cmdheight + (vim.o.laststatus > 0 and 1 or 0)
    win_opts = { relative = "editor", row = -below, col = 0, width = vim.o.columns - 2 }
    remove_space = function() end
  else
    -- just above the cursor line (its 3 rows end on the row above it), lined up with the start of
    -- the line. set relative = "cursor" here rather than relying on the user's snacks input style
    local textoff = vim.fn.getwininfo(win)[1].textoff
    local width = math.max(math.min(input_opts.max_width, vim.api.nvim_win_get_width(win) - textoff - 4),
      input_opts.min_width)
    win_opts = { relative = "cursor", row = -3, col = -(vim.fn.wincol() - 1 - textoff) - 1, width = width }
    remove_space = make_space(buf, win, 3 + input_opts.padding) -- the input is 3 rows with its border
  end
  local unhighlight = highlight(buf, from, to)
  vim.cmd.redraw() -- the input may be placed relative to the cursor's screen row, which may have moved

  local submitted = false
  local input = Snacks.input({ prompt = input_opts.title, win = win_opts }, function(request)
    remove_space()
    if not request or vim.trim(request) == "" or not vim.api.nvim_buf_is_valid(buf) then
      unhighlight()
      return
    end
    submitted = true
    if vim.bo[buf].modified then
      vim.api.nvim_buf_call(buf, function()
        vim.cmd("silent update")
      end)
    end
    if config.options.edit.mode == "session" then
      run_session(file, lines, request, unhighlight)
    else
      run(cwd, path, lines, request, unhighlight)
    end
  end)
  -- clean up too if the input closes some other way (without calling back)
  if input and input.win then
    vim.api.nvim_create_autocmd("WinClosed", {
      pattern = tostring(input.win),
      once = true,
      callback = function()
        remove_space()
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
