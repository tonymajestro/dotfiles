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
    -- "bottom" only: the split's height, as a fraction of the editor (0.3 = 30%) or a number of lines
    height = 0.3,
    -- function(cmd: string): (terminal: snacks.win?, created: boolean?) that shows or hides the
    -- terminal running cmd, for full control over the window. Overrides position and height.
    -- nil uses snacks.nvim's terminal
    toggle = nil,
    -- keys that close the terminal, mapped in its buffer in terminal and normal mode, e.g. { "<Esc><Esc>" }.
    -- Claude no longer receives them. A double <Esc> keeps single <Esc> for Claude (it interrupts Claude
    -- and closes its menus), which then arrives after 'timeoutlen'; a single "<Esc>" closes at once
    close_keys = {},
  },
  edit = {
    -- model for the short-lived process that edits files; a fast one keeps edits quick
    model = "haiku",
    -- built-in tools it may use: reading and editing files only, so it never asks for permission
    tools = "Read,Edit",
    -- more arguments; these skip loading MCP servers and skills to start faster
    args = { "--no-session-persistence", "--strict-mcp-config", "--disable-slash-commands" },
    -- the request sent to Claude: path, lines ("12" or "12-20") and what you typed
    prompt = [[In %s, lines %s: %s

Read the file, then make the change with the Edit tool. Change other parts of the file only if the
request needs it. Reply with one short line saying what you changed.]],
    input = {
      title = "claude",
      -- where the input opens: "line" just above the lines being changed (blank space opens for it, and
      -- those lines stay put on screen), or "bottom" across the bottom of the screen
      position = "line",
      -- "line" only: the input starts as wide as the window allows, between these widths
      min_width = 40,
      max_width = 100,
      -- "line" only: blank lines kept between the input and the code above it
      padding = 1,
    },
    -- highlight the lines being changed until Claude is done (highlight group ClaudeEditLines)
    highlight = true,
  },
}

---@type claude.Config
M.options = vim.deepcopy(defaults)

---@param opts? claude.Config|{}
function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
end

return M
