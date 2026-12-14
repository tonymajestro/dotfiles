local claude = require("claude")
local terminal = require("claude.terminal")

local function setup(terminal_opts)
  claude.setup({ terminal = vim.tbl_extend("force", { cmd = "cat", continue = false }, terminal_opts or {}) })
end

-- toggle the terminal open, check it's the current buffer
local function open()
  local term = claude.toggle()
  T.ok(term, "toggle returned the terminal")
  T.wait(function()
    return vim.bo.buftype == "terminal"
  end, 3000, "the terminal to be current")
  return term
end

-- lines highlighted by send_selection
local function highlighted(buf)
  return vim.tbl_map(function(m)
    return m[2] + 1
  end, vim.api.nvim_buf_get_extmarks(buf, vim.api.nvim_create_namespace("claude_selection"), 0, -1, {}))
end

-- run fn(dir) with Claude Code's session files read from dir
local function with_sessions(fn)
  local session = require("claude.session")
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  local old = session.dir
  session.dir = dir .. "/"
  local ok, err = pcall(fn, dir)
  session.dir = old
  if not ok then
    error(err, 0)
  end
end

-- press key in terminal mode
local function press_in_terminal(key)
  vim.cmd("startinsert")
  T.keys(key)
  vim.wait(30)
end

-- open and close with key (a close key) three times
local function close_keys_test(position, key)
  key = key or "<Esc>"
  setup({ position = position, close_keys = { key } })
  local path = T.open_file()
  for round = 1, 3 do
    open()
    T.eq(vim.fn.maparg(key, "t", false, true).desc, "Close Claude Code", key .. " mapping, round " .. round)
    press_in_terminal(key)
    T.eq(vim.api.nvim_buf_get_name(0), path, "back on the file, round " .. round)
  end
end

return {
  { "cmd adds escaped args and --continue with a fallback", function()
    claude.setup({ terminal = { cmd = "claude", args = { "--settings", '{"tui":"default"}' } } })
    local base = "claude " .. vim.fn.shellescape("--settings") .. " " .. vim.fn.shellescape('{"tui":"default"}')
    T.eq(terminal.cmd(), base .. " --continue || " .. base, "cmd")
  end },

  { "cmd adds the permission mode", function()
    claude.setup({ terminal = { cmd = "claude", continue = false, permission_mode = "auto" } })
    T.eq(terminal.cmd(), "claude " .. vim.fn.shellescape("--permission-mode") .. " " .. vim.fn.shellescape("auto"), "cmd")
  end },

  { "cmd without continue", function()
    claude.setup({ terminal = { cmd = "claude", continue = false } })
    T.eq(terminal.cmd(), "claude", "cmd")
  end },

  { "reference to one line and to a range", function()
    local file = vim.fn.getcwd() .. "/lua/foo.lua"
    T.eq(terminal.reference(file, 3, 3), "@lua/foo.lua#L3", "one line")
    T.eq(terminal.reference(file, 3, 7), "@lua/foo.lua#L3-7", "range")
  end },

  { "bottom: opens a split of the configured height", function()
    setup({ position = "bottom", height = 0.3 }) -- not the default 0.4, so the option is what's tested
    T.open_file()
    open()
    T.eq(#T.windows(), 2, "windows")
    local height = vim.api.nvim_win_get_height(0)
    T.ok(math.abs(height - 0.3 * vim.o.lines) <= 2, "height about 30% (got " .. height .. ")")
  end },

  { "bottom: toggling again closes the split", function()
    setup({ position = "bottom" })
    T.open_file()
    open()
    claude.toggle()
    T.eq(#T.windows(), 1, "windows")
    T.eq(vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t"), "file.txt", "back on the file")
  end },

  { "current: replaces the buffer and goes back with the cursor where it was", function()
    setup({ position = "current" })
    local path = T.open_file()
    local win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_cursor(win, { 20, 3 })
    open()
    T.eq(vim.api.nvim_get_current_win(), win, "same window")
    T.eq(#T.windows(), 1, "windows")
    claude.toggle()
    T.eq(vim.api.nvim_buf_get_name(0), path, "back on the file")
    T.eq(vim.api.nvim_win_get_cursor(win), { 20, 3 }, "cursor")
    T.eq(#T.windows(), 1, "windows")
  end },

  { "current: opens and closes repeatedly", function()
    setup({ position = "current" })
    local path = T.open_file()
    for round = 1, 3 do
      open()
      claude.toggle()
      T.eq(vim.api.nvim_buf_get_name(0), path, "back on the file, round " .. round)
    end
  end },

  { "toggle's position overrides terminal.position for that call", function()
    setup({ position = "bottom" })
    local path = T.open_file()
    local win = vim.api.nvim_get_current_win()
    T.ok(claude.toggle({ position = "current" }), "toggle returned the terminal")
    T.wait(function() return vim.bo.buftype == "terminal" end, 3000, "the terminal to be current")
    T.eq(vim.api.nvim_get_current_win(), win, "same window")
    T.eq(#T.windows(), 1, "windows")
    claude.toggle({ position = "current" })
    T.eq(vim.api.nvim_buf_get_name(0), path, "back on the file")
    open() -- no position: the configured bottom split
    T.eq(#T.windows(), 2, "windows")
  end },

  { "the other position moves the shown terminal, keeping the session", function()
    setup({ position = "bottom" })
    local path = T.open_file()
    local file_win = vim.api.nvim_get_current_win()
    local term = open()
    local buf, job = term.buf, vim.b[term.buf].terminal_job_id
    T.eq(#T.windows(), 2, "bottom split")
    -- from the split to the window it was opened from
    claude.toggle({ position = "current" })
    T.wait(function() return vim.bo.buftype == "terminal" end, 3000, "the terminal to be current")
    T.eq(#T.windows(), 1, "the split closed")
    T.eq(vim.api.nvim_get_current_win(), file_win, "in the file's window")
    T.eq(vim.api.nvim_get_current_buf(), buf, "same terminal buffer")
    T.eq(vim.fn.jobwait({ job }, 0)[1], -1, "same session still running")
    -- and back to a split: the window gets the file back
    claude.toggle({ position = "bottom" })
    T.wait(function() return #T.windows() == 2 end, 3000, "the split to open")
    T.eq(vim.api.nvim_win_get_buf(file_win), vim.fn.bufnr(path), "file back in its window")
    T.eq(vim.api.nvim_get_current_buf(), buf, "same terminal buffer in the split")
    -- and closed
    claude.toggle({ position = "bottom" })
    T.eq(#T.windows(), 1, "closed")
    T.eq(vim.api.nvim_buf_get_name(0), path, "back on the file")
  end },

  { "close hides the terminal at either position, and leaves nothing open", function()
    setup({ position = "bottom" })
    local path = T.open_file()
    for _, position in ipairs({ "current", "bottom" }) do
      T.ok(claude.toggle({ position = position }), "toggle returned the terminal")
      T.wait(function() return vim.bo.buftype == "terminal" end, 3000, "the terminal to be current (" .. position .. ")")
      claude.close()
      T.eq(#T.windows(), 1, "windows after close (" .. position .. ")")
      T.eq(vim.api.nvim_buf_get_name(0), path, "back on the file (" .. position .. ")")
    end
    claude.close() -- already hidden: nothing happens
    T.eq(#T.windows(), 1, "windows after closing a hidden terminal")
    T.eq(vim.api.nvim_buf_get_name(0), path, "still on the file")
  end },

  { "current: takes the place of another terminal filling the window, and closes back to its file", function()
    setup({ position = "current" })
    local path = T.open_file()
    local win = vim.api.nvim_get_current_win()
    -- another snacks terminal (a shell, say) in place of the file
    local other = Snacks.terminal.open("cat -", { win = { position = "current" } }) -- not Claude's "cat"
    T.wait(function() return vim.bo.buftype == "terminal" end, 3000, "the other terminal to be current")
    local term = open()
    T.eq(#T.windows(), 1, "windows")
    T.eq(vim.api.nvim_get_current_win(), win, "same window")
    T.eq(vim.api.nvim_get_current_buf(), term.buf, "Claude's terminal in it")
    T.ok(vim.api.nvim_buf_is_valid(other.buf), "the other terminal still runs")
    claude.close()
    T.eq(#T.windows(), 1, "windows after close")
    T.eq(vim.api.nvim_buf_get_name(0), path, "back on the file, not the other terminal")
  end },

  { "close_keys close a terminal opened at the other position", function()
    setup({ position = "bottom", close_keys = { "<Esc>" } })
    local path = T.open_file()
    claude.toggle({ position = "current" })
    T.wait(function() return vim.bo.buftype == "terminal" end, 3000, "the terminal to be current")
    press_in_terminal("<Esc>")
    T.eq(#T.windows(), 1, "windows")
    T.eq(vim.api.nvim_buf_get_name(0), path, "back on the file")
  end },

  { "close_keys close the bottom split every time it's shown", function()
    close_keys_test("bottom")
  end },

  { "close_keys close the current-window terminal every time it's shown", function()
    close_keys_test("current")
  end },

  { "close_keys can be a double <Esc>, and a single <Esc> doesn't close", function()
    close_keys_test("bottom", "<Esc><Esc>")
    open()
    press_in_terminal("<Esc>")
    T.eq(vim.bo.buftype, "terminal", "still in the terminal after one <Esc>")
  end },

  { "redraw_on_show sends <C-l> when the terminal is shown again, not when it starts", function()
    for _, enabled in ipairs({ true, false }) do
      setup({ position = "bottom", redraw_on_show = enabled })
      T.open_file()
      local sent = {}
      local chan_send = vim.api.nvim_chan_send
      vim.api.nvim_chan_send = function(chan, data)
        sent[#sent + 1] = data
        return chan_send(chan, data)
      end
      local ok, err = pcall(function()
        open()
        vim.wait(100)
        T.eq(#sent, 0, "nothing sent on start (redraw_on_show = " .. tostring(enabled) .. ")")
        claude.toggle()
        open()
        vim.wait(100)
        T.eq(sent, enabled and { "\12" } or {}, "sent on show (redraw_on_show = " .. tostring(enabled) .. ")")
      end)
      vim.api.nvim_chan_send = chan_send
      if not ok then
        error(err, 0)
      end
      vim.cmd("silent! only!")
      for _, t in ipairs(Snacks.terminal.list()) do
        pcall(vim.api.nvim_buf_delete, t.buf, { force = true })
      end
    end
  end },

  { "send_selection highlights the selected lines until the terminal is toggled", function()
    setup({ position = "bottom" })
    T.open_file()
    local buf = vim.api.nvim_get_current_buf()
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    T.keys("Vj")
    claude.send_selection()
    T.eq(highlighted(buf), { 2, 3 }, "highlighted lines")
    T.eq(vim.fn.hlexists("ClaudeSelection"), 1, "ClaudeSelection defined")
    claude.toggle()
    T.eq(highlighted(buf), {}, "cleared by the toggle")
  end },

  { "send_selection's highlight clears once Claude has answered the next prompt", function()
    with_sessions(function(dir)
      setup({ position = "bottom" })
      T.open_file()
      local buf = vim.api.nvim_get_current_buf()
      open()
      local term = Snacks.terminal.get(terminal.cmd(), { create = false })
      local pid = vim.b[term.buf].terminal_job_pid
      local function status(s)
        vim.fn.writefile({ vim.json.encode({ status = s }) }, dir .. "/" .. pid .. ".json")
        vim.wait(100)
      end
      -- a task still running when the selection is sent: its end doesn't clear the highlight
      status("busy")
      claude.toggle()
      vim.api.nvim_win_set_cursor(0, { 5, 0 })
      T.keys("V")
      claude.send_selection()
      T.eq(highlighted(buf), { 5 }, "highlighted")
      status("idle")
      T.eq(highlighted(buf), { 5 }, "still highlighted when the earlier task ends")
      status("busy") -- the prompt about the selection
      T.eq(highlighted(buf), { 5 }, "still highlighted while Claude works")
      status("idle")
      T.eq(highlighted(buf), {}, "cleared once Claude has answered")
    end)
  end },

  { "highlight_selection = false leaves the selection unhighlighted", function()
    setup({ position = "bottom", highlight_selection = false })
    T.open_file()
    local buf = vim.api.nvim_get_current_buf()
    T.keys("V")
    claude.send_selection()
    T.eq(highlighted(buf), {}, "highlighted lines")
  end },

  { "reload: files changed on disk update in their buffers while the terminal runs", function()
    for _, enabled in ipairs({ true, false }) do
      setup({ position = "bottom", reload = enabled })
      local path = T.open_file(3)
      local buf = vim.api.nvim_get_current_buf()
      open()
      vim.fn.writefile({ "changed by Claude", "line 2", "line 3", "line 4" }, path)
      vim.wait(200)
      T.eq(vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1], enabled and "changed by Claude" or "line 1",
        "first line (reload = " .. tostring(enabled) .. ")")
      vim.cmd("silent! only!")
      for _, t in ipairs(Snacks.terminal.list()) do
        pcall(vim.api.nvim_buf_delete, t.buf, { force = true })
      end
      vim.wait(100) -- the reload timer stops once the terminal is gone
    end
  end },

  { "a custom toggle gets the command", function()
    local got
    setup({ toggle = function(cmd)
      got = cmd
    end })
    claude.toggle()
    T.eq(got, "cat", "toggle called with cmd")
  end },

  { "is_terminal", function()
    setup()
    T.open_file()
    T.eq(claude.is_terminal(0), false, "file buffer")
    open()
    T.eq(claude.is_terminal(0), true, "Claude terminal")
    vim.cmd("tabnew | terminal")
    T.wait(function()
      return vim.bo.buftype == "terminal"
    end)
    T.eq(claude.is_terminal(0), false, "another terminal")
  end },

  { "send_selection types a reference to the selection", function()
    setup({ position = "bottom" })
    T.open_file()
    local ref = terminal.reference(vim.api.nvim_buf_get_name(0), 2, 3)
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    T.keys("Vj")
    claude.send_selection()
    local term = Snacks.terminal.get(terminal.cmd(), { create = false })
    T.ok(term, "terminal started")
    T.wait(function()
      return table.concat(vim.api.nvim_buf_get_lines(term.buf, 0, -1, false), "\n"):find(ref, 1, true) ~= nil
    end, 5000, "the reference in the terminal")
  end },
}
