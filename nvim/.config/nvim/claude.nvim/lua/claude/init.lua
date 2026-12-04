-- claude.nvim: Claude Code in Neovim. Requires snacks.nvim (its terminal).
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
  -- default = true: a colorscheme or the user's config can set its own
  vim.api.nvim_set_hl(0, "ClaudeSelection", { link = "DiffAdd", default = true })
end

-- calling a function before setup() uses the defaults
local function ensure_setup()
  if not did_setup then
    M.setup()
  end
end

--- show or hide the Claude Code terminal. Shown at the other position, it moves there (same session)
---@param opts? { position?: "bottom"|"current" } position: for this call, instead of terminal.position
function M.toggle(opts)
  ensure_setup()
  return require("claude.terminal").toggle(opts)
end

--- hide the Claude Code terminal wherever it's shown; does nothing when it's hidden
function M.close()
  ensure_setup()
  return require("claude.terminal").close()
end

--- open the terminal and type a reference to the selected lines, e.g. "@lua/foo.lua#L10-20 "
---@param opts? { position?: "bottom"|"current" } see toggle()
function M.send_selection(opts)
  ensure_setup()
  return require("claude.terminal").send_selection(opts)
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
