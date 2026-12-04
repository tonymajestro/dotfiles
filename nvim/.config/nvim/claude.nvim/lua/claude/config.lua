local M = {}

---@class claude.Config
local defaults = {
  terminal = {
    -- the Claude Code executable
    cmd = "claude",
    -- extra arguments for the interactive session, e.g. { "--settings", '{"tui":"default"}' }
    args = {},
    -- the session's permission mode (--permission-mode), e.g. "auto"; nil leaves Claude Code's default.
    -- edit.mode = "session" sends requests while the terminal is hidden, so pick a mode that doesn't stop
    -- to ask for edits: a request that needs more permission fails instead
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
    -- who makes the change:
    --   "oneshot": a short-lived Claude Code process on a fast model. Quick (a few seconds) and needs no
    --              running session, but knows nothing of your conversation
    --   "session": the interactive session in the terminal, which has your conversation's context. It
    --              has a subagent on the fast model make the edit. The request is typed into the session
    --              while the terminal stays hidden (it's started, briefly shown, if it isn't running); if
    --              Claude would have to ask you something or for more permission, the edit fails with an
    --              error instead. Pair it with terminal.permission_mode, e.g. "auto"
    mode = "oneshot",
    -- model for the edits: the oneshot process, or the session's subagent ("haiku", "sonnet", ...)
    model = "haiku",
    -- "oneshot" only: built-in tools it may use: reading and editing files only
    tools = "Read,Edit",
    -- "session" only: seconds to wait for an edit before giving up
    timeout = 300,
    -- "session" only: the message typed into the session after a "[nvim-edit <id>]" tag: path, lines,
    -- request and model. Claude replies "NVIM_EDIT_FAILED: <reason>" when it can't make the change; that
    -- reason is shown as an error. Kept on one line: newlines would send it early
    session_prompt = 'In %s, lines %s: %s (Sent from Neovim while this terminal is hidden: nobody can answer '
      .. 'questions or permission prompts. Have a subagent make the change: use the Agent tool with model "%s", '
      .. 'giving it the file, the lines, the request and any context from this conversation it needs. If you '
      .. 'would need to ask the user anything, or the change needs a permission you do not have, do not attempt '
      .. 'it: reply with one line, "NVIM_EDIT_FAILED: <reason>". Otherwise reply with one short line saying '
      .. 'what changed.)',
    -- "oneshot" only: more arguments; these skip loading MCP servers and skills to start faster
    args = { "--no-session-persistence", "--strict-mcp-config", "--disable-slash-commands" },
    -- "oneshot" only: the request sent to Claude: path, lines ("12" or "12-20") and what you typed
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
