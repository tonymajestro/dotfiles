local M = {}

---@class claude.Config
local defaults = {
  terminal = {
    -- the Claude Code executable
    cmd = "claude",
    -- extra arguments for the interactive session, e.g. { "--settings", '{"tui":"default"}' }
    args = {},
    -- the session's permission mode (--permission-mode), e.g. "auto"; nil leaves Claude Code's default
    permission_mode = nil,
    -- continue the most recent conversation in the working directory (falls back to a new one)
    continue = true,
    -- where the terminal opens: "bottom", a split across the bottom of the editor, or "current", in
    -- place of the current window's buffer
    position = "bottom",
    -- "bottom" only: the split's height, as a fraction of the editor (0.4 = 40%) or a number of lines
    height = 0.4,
    -- function(cmd: string): (terminal: snacks.win?, created: boolean?) that shows or hides the
    -- terminal running cmd, for full control over the window. Overrides position and height.
    -- nil uses snacks.nvim's terminal
    toggle = nil,
    -- keys that close the terminal, mapped in its buffer in terminal and normal mode, e.g. { "<Esc><Esc>" }.
    -- Claude no longer receives them. A double <Esc> keeps single <Esc> for Claude (it interrupts Claude
    -- and closes its menus), which then arrives after 'timeoutlen'; a single "<Esc>" closes at once
    close_keys = {},
    -- send <C-l> each time the terminal is shown again, so Claude Code redraws. Its classic renderer
    -- (tui = "default") otherwise draws the prompt a line below its cursor after being hidden and shown
    redraw_on_show = true,
    -- send_selection: highlight the selected lines (highlight group ClaudeSelection, DiffAdd by default)
    -- until Claude has answered the next prompt, or the terminal is toggled
    highlight_selection = true,
    -- while the terminal runs, check open buffers for changes on disk every second (:checktime), so the
    -- files Claude edits update on screen ('autoread' reloads them; unsaved buffers get Neovim's prompt)
    reload = true,
  },
}

---@type claude.Config
M.options = vim.deepcopy(defaults)

---@param opts? claude.Config|{}
function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
end

return M
