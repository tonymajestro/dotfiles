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

  local ref = ("@%s#L%d%s "):format(vim.fn.fnamemodify(file, ":."), from, to > from and ("-" .. to) or "")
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

return M
