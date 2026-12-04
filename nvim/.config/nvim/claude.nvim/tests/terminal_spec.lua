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
    setup({ position = "bottom", height = 0.3 })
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
