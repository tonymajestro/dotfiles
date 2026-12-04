local claude = require("claude")

local ns_space = vim.api.nvim_create_namespace("claude_edit_space")
local ns_lines = vim.api.nvim_create_namespace("claude_edit_lines")

local function setup(edit_opts)
  claude.setup({
    terminal = { cmd = T.fake_claude, continue = false },
    edit = edit_opts or {},
  })
end

local function marks(buf, ns)
  return #vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})
end

-- open the input and return its window
local function open_input()
  claude.edit()
  local win
  T.wait(function()
    win = T.input_win()
    return win ~= nil
  end, 2000, "the input")
  return win
end

local submit = T.submit

local function cancel()
  T.keys("<Esc>")
  T.wait(function()
    return T.input_win() == nil
  end, 2000, "the input to close")
end

return {
  { "line: input opens above the line with a blank line between it and the code", function()
    setup()
    T.open_file()
    local main = vim.api.nvim_get_current_win()
    vim.cmd("normal! 20Gzz")
    vim.cmd.redraw()
    local row = T.screen_row(main, 20)
    local win = open_input()
    vim.cmd.redraw()
    T.eq(T.screen_row(main, 20), row, "line 20 stays on its screen row")
    local top = T.border_pos(win)[1]
    T.eq(top + 2, row - 1, "input's bottom border on the row above the line")
    T.eq(T.screen_row(main, 19), top - 2, "a blank line between the code above and the input")
    cancel()
  end },

  { "line: input lines up with the start of the line", function()
    setup()
    T.open_file()
    local main = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_cursor(main, { 20, 4 })
    local text_col = vim.api.nvim_win_get_position(main)[2] + vim.fn.getwininfo(main)[1].textoff
    local win = open_input()
    T.eq(T.border_pos(win)[2] + 1, text_col, "input text starts in the line's first column")
    cancel()
  end },

  { "line: cancelling removes the blank lines, restores the view and the highlight", function()
    setup()
    T.open_file()
    local buf = vim.api.nvim_get_current_buf()
    local main = vim.api.nvim_get_current_win()
    vim.cmd("normal! 20Gzz")
    vim.cmd.redraw()
    local view = vim.fn.winsaveview()
    open_input()
    T.eq(marks(buf, ns_space), 1, "blank lines while open")
    T.eq(marks(buf, ns_lines), 1, "highlight while open")
    cancel()
    T.eq(marks(buf, ns_space), 0, "blank lines after")
    T.eq(marks(buf, ns_lines), 0, "highlight after")
    T.eq(vim.fn.winsaveview().topline, view.topline, "topline")
    T.eq(vim.api.nvim_get_current_win(), main, "back in the file's window")
  end },

  { "visual: highlights the selection, input above its first line", function()
    setup()
    T.open_file()
    local buf = vim.api.nvim_get_current_buf()
    vim.cmd("normal! 20Gzz")
    vim.api.nvim_win_set_cursor(0, { 24, 0 })
    T.keys("Vkk") -- lines 22-24, selected upwards
    open_input()
    local rows = vim.tbl_map(function(m)
      return m[2] + 1
    end, vim.api.nvim_buf_get_extmarks(buf, ns_lines, 0, -1, {}))
    T.eq(rows, { 22, 23, 24 }, "highlighted lines")
    cancel()
    T.eq(vim.api.nvim_win_get_cursor(0)[1], 22, "cursor on the first selected line")
  end },

  { "bottom: input across the bottom, above the status line", function()
    setup({ input = { position = "bottom" } })
    T.open_file()
    local buf = vim.api.nvim_get_current_buf()
    local win = open_input()
    local top = T.border_pos(win)[1]
    local status_row = vim.o.lines - vim.o.cmdheight - 1
    T.eq(top + 2, status_row - 1, "bottom border on the row above the status line")
    T.eq(vim.api.nvim_win_get_width(win), vim.o.columns - 2, "full width")
    T.eq(marks(buf, ns_space), 0, "no blank lines")
    T.eq(marks(buf, ns_lines), 1, "highlight")
    cancel()
  end },

  { "submit: saves the file, runs claude and reloads the change", function()
    setup()
    local path = T.open_file(10)
    local buf = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(buf, 0, 1, false, { "unsaved change" })
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    open_input()
    submit("change it")
    T.wait(function()
      return vim.api.nvim_buf_get_lines(buf, -2, -1, false)[1] == "-- edited by fake claude"
    end, 5000, "the edit to reload")
    T.eq(vim.fn.readfile(path)[1], "unsaved change", "saved before running claude")
    T.eq(marks(buf, ns_lines), 0, "highlight cleared")
    T.eq(vim.bo[buf].modified, false, "buffer matches the file")
  end },

  { "submit: quiet on success, warns on failure", function()
    setup()
    T.open_file(10)
    local messages = {}
    local notify = vim.notify
    vim.notify = function(msg, level)
      messages[#messages + 1] = { msg = msg, level = level }
    end
    local ok, err = pcall(function()
      open_input()
      submit("change it")
      T.wait(function()
        return vim.api.nvim_buf_get_lines(0, -2, -1, false)[1] == "-- edited by fake claude"
      end, 5000, "the edit")
      T.eq(#messages, 0, "messages on success")
      open_input()
      submit("FAIL please")
      T.wait(function()
        return #messages > 0
      end, 5000, "the failure warning")
      T.eq(messages[1].level, vim.log.levels.WARN, "level")
      T.ok(messages[1].msg:find("fake failure", 1, true), "message has the error: " .. messages[1].msg)
    end)
    vim.notify = notify
    if not ok then
      error(err, 0)
    end
  end },

  { "empty request does nothing", function()
    setup()
    local path = T.open_file(10)
    local buf = vim.api.nvim_get_current_buf()
    open_input()
    submit("")
    vim.wait(300)
    T.eq(#vim.fn.readfile(path), 10, "file unchanged")
    T.eq(marks(buf, ns_lines), 0, "highlight cleared")
  end },

  { "warns without a file", function()
    setup()
    local messages = {}
    local notify = vim.notify
    vim.notify = function(msg)
      messages[#messages + 1] = msg
    end
    claude.edit()
    vim.notify = notify
    T.eq(T.input_win(), nil, "no input")
    T.ok(messages[1] and messages[1]:find("Open a file", 1, true), "warning")
  end },
}
