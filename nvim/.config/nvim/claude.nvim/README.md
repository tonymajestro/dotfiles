# claude.nvim

Claude Code in Neovim:

- **Terminal**: toggle an interactive Claude Code session in a terminal. It continues the most recent
  conversation in the working directory.
- **Send selection**: open the session with a reference to the selected lines, like `@lua/foo.lua#L10-20`,
  typed into Claude's prompt.
- **Edit in place**: ask Claude to change the current line or a selection without leaving the file. An
  input opens above the lines (or across the bottom of the screen), and the file reloads when the change
  is done. Either a short-lived Claude Code process on a fast model makes the change (quick, but it knows
  nothing of your conversation), or your terminal session does, through a subagent on a fast model, with
  the conversation's context and without the terminal showing.

## Requirements

- Neovim 0.11+
- [Claude Code](https://claude.com/claude-code) (`claude` on your `PATH`)
- [snacks.nvim](https://github.com/folke/snacks.nvim), with `input` enabled

## Install

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "<you>/claude.nvim",
  dependencies = { "folke/snacks.nvim" },
  opts = {},
  keys = {
    { "<C-'>",      function() require("claude").toggle() end,         mode = { "n", "t" }, desc = "Toggle Claude Code" },
    { "<C-'>",      function() require("claude").send_selection() end, mode = "x",          desc = "Send selection to Claude Code" },
    { "<leader>cc", function() require("claude").edit() end,           mode = { "n", "x" }, desc = "Ask Claude to change line/selection" },
  },
}
```

The plugin sets no keymaps of its own.

## Options

Defaults (see `lua/claude/config.lua`):

```lua
{
  terminal = {
    cmd = "claude",
    args = {},          -- e.g. { "--settings", '{"tui":"default"}' }
    permission_mode = nil, -- --permission-mode for the session, e.g. "auto"
    continue = true,    -- continue the most recent conversation
    position = "bottom", -- "bottom": a split across the bottom; "current": in place of the current buffer
    height = 0.3,       -- "bottom" only: fraction of the editor (0.3 = 30%) or a number of lines
    toggle = nil,       -- function(cmd) -> terminal, created, for full control (overrides position/height)
    close_keys = {},    -- keys that close the terminal, e.g. { "<Esc><Esc>" }; Claude no longer receives them
  },
  edit = {
    mode = "oneshot",   -- "oneshot": a short-lived process; "session": the terminal's session (see below)
    model = "haiku",    -- the oneshot process's model, or the session's subagent's
    tools = "Read,Edit", -- "oneshot" only
    timeout = 300,      -- "session" only: seconds to wait for the change
    session_prompt = "...", -- "session" only: string.format template: path, lines, request, model
    args = { "--no-session-persistence", "--strict-mcp-config", "--disable-slash-commands" }, -- "oneshot" only
    prompt = "...",     -- "oneshot" only: string.format template: path, lines, request
    input = {
      title = "claude",
      position = "line", -- "line": above the lines being changed; "bottom": across the bottom of the screen
      min_width = 40,    -- "line" only
      max_width = 100,   -- "line" only
      padding = 1,       -- "line" only: blank lines between the input and the code above it
    },
    highlight = true,   -- highlight the lines being changed
  },
}
```

### Edits through the session

With `edit.mode = "session"`, `edit()` types the request into the terminal's session, tagged
`[nvim-edit <id>]`, while the terminal stays hidden. If no session is running it starts one: the
terminal shows for a moment, since snacks.nvim shows a terminal it starts. The message asks Claude to
have a subagent on `edit.model` make the change. The instructions travel with each message rather than
in the system prompt, because a continued conversation keeps the system prompt it started with.

Nobody can answer the session while its terminal is hidden, so the edit fails with an error instead of
waiting:

- Claude replies `NVIM_EDIT_FAILED: <reason>` when it would have to ask you something or needs a
  permission it doesn't have. The reason is shown.
- When the session stops for a question or a permission prompt anyway, the prompt is dismissed with
  `<Esc>`, so the session isn't left stuck.
- After `edit.timeout` seconds without an answer.

Start the session in a mode that doesn't stop to ask for edits, e.g. `terminal.permission_mode = "auto"`.
It watches the session's status in `~/.claude/sessions/` and reads the reply from the conversation's
transcript in `~/.claude/projects/`.

## API

| Function | |
|---|---|
| `require("claude").toggle()` | Show or hide the Claude Code terminal |
| `require("claude").send_selection()` | Open the terminal with a reference to the selected lines |
| `require("claude").edit()` | Ask Claude to change the current line or selection |
| `require("claude").is_terminal(buf)` | Whether a buffer is the Claude Code terminal |
| `require("claude").session(buf)` | The session running in a terminal buffer (`name`, `status`, ...), or `nil` |

`is_terminal` and `session` are useful for a status line.

## Highlights

| Group | |
|---|---|
| `ClaudeEditLines` | Lines being changed by `edit()`. Defaults to `DiagnosticInfo`'s color blended into the background |

## Tests

From the plugin folder:

```sh
nvim --headless --clean -l tests/run.lua           # everything
nvim --headless --clean -l tests/run.lua "edit_spec" # tests whose "file: name" contains the text
```

The tests run against a clean Neovim with snacks.nvim's defaults, found at `$SNACKS_PATH` or where
lazy.nvim installs it. They never run Claude Code: the terminal runs `cat`, edits run
`tests/fixtures/fake-claude`, and session edits go to `tests/fixtures/fake-claude-session`. A test that
runs longer than `$TEST_LIMIT_MS` (default 5000) fails and stops the run.
