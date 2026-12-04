-- Terminals (<C-/> shell, <leader>cc Claude Code) open in the current window and replace the buffer there.
-- Each key toggles its own terminal: pressed in that terminal it goes back to the buffer the terminals
-- replaced (cursor and scroll position restored); pressed in the other terminal it switches straight to it.

local M = {}

-- detach the snacks terminal shown in the current window, the way Snacks.win:hide() does but without
-- closing the window. otherwise snacks' fixbuf sees another buffer opening in "its" window, closes the
-- window and reopens that buffer in a new one, which loses the cursor position
local function detach()
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  for _, term in ipairs(Snacks.terminal.list()) do
    if term.buf == buf and term.win == win then
      if term.augroup then
        pcall(vim.api.nvim_del_augroup_by_id, term.augroup)
        term.augroup = nil
      end
      term.win = nil
      term.closed = true
    end
  end
end

-- go back to the buffer the terminal replaced
local function go_back()
  detach()
  local ret = vim.w.term_return
  if ret and vim.api.nvim_buf_is_valid(ret.buf) then
    vim.cmd.buffer(ret.buf)
    vim.fn.winrestview(ret.view)
  else
    local alt = vim.fn.bufnr("#")
    if alt > 0 and vim.fn.buflisted(alt) == 1 then
      vim.cmd.buffer(alt)
    else
      vim.cmd.bprevious()
    end
  end
end

---@param cmd? string command to run, or nil for a shell
---@return snacks.win? terminal the terminal, when it was opened (nil when toggled off)
---@return boolean? created whether the terminal was just started
function M.toggle(cmd)
  local term = Snacks.terminal.get(cmd, { create = false })
  if term and term.buf == vim.api.nvim_get_current_buf() then
    go_back()
    return
  end
  if vim.bo.buftype == "terminal" then
    detach() -- switching from another terminal: keep returning to the buffer saved before it
  else
    vim.w.term_return = { buf = vim.api.nvim_get_current_buf(), view = vim.fn.winsaveview() }
  end
  local created
  term, created = Snacks.terminal.get(cmd)
  if not created then
    term:show()
  end
  return term, created
end

return M
