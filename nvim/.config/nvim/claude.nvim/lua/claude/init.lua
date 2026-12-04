-- claude.nvim: Claude Code in Neovim. Requires snacks.nvim (terminal and input).
--
--   require("claude").setup(opts)   -- options: see lua/claude/config.lua
--
-- It sets no keymaps; map the functions below.
local config = require("claude.config")

local M = {}

local did_setup = false

---@param opts? claude.Config|{}
function M.setup(opts)
  config.setup(opts)
  did_setup = true
  local edit = require("claude.edit")
  edit.define_highlight()
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("claude_highlights", { clear = true }),
    callback = edit.define_highlight,
  })
  -- map terminal.close_keys in the Claude terminal's buffer when it starts
  vim.api.nvim_create_autocmd("TermOpen", {
    group = vim.api.nvim_create_augroup("claude_terminal_keys", { clear = true }),
    callback = function(ev)
      if not require("claude.terminal").is_terminal(ev.buf) then
        return
      end
      for _, key in ipairs(config.options.terminal.close_keys or {}) do
        vim.keymap.set({ "t", "n" }, key, M.toggle, { buffer = ev.buf, desc = "Close Claude Code" })
      end
    end,
  })
end

-- calling a function before setup() uses the defaults
local function ensure_setup()
  if not did_setup then
    M.setup()
  end
end

--- show or hide the Claude Code terminal
function M.toggle()
  ensure_setup()
  return require("claude.terminal").toggle()
end

--- open the terminal and type a reference to the selected lines, e.g. "@lua/foo.lua#L10-20 "
function M.send_selection()
  ensure_setup()
  return require("claude.terminal").send_selection()
end

--- ask Claude to change the current line or the selection, without leaving the file
function M.edit()
  ensure_setup()
  return require("claude.edit").edit()
end

--- whether a buffer is the Claude Code terminal
---@param buf? integer default the current buffer
function M.is_terminal(buf)
  ensure_setup()
  return require("claude.terminal").is_terminal(buf)
end

--- the Claude Code session running in a terminal buffer (fields include name and status), or nil
---@param buf? integer default the current buffer
function M.session(buf)
  return require("claude.session").get(buf)
end

return M
