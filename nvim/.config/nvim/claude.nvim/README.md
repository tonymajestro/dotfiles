# claude.nvim

Claude Code in Neovim:

- **Terminal**: toggle an interactive Claude Code session in a terminal. It continues the most recent
  conversation in the working directory.
- **Send selection**: open the session with a reference to the selected lines, like `@lua/foo.lua#L10-20`,
  typed into Claude's prompt.
- **Edit in place**: ask Claude to change the current line or a selection without leaving the file. An
  input opens above the lines (or across the bottom of the screen), and the file reloads when the change
  is done. A short-lived Claude Code process on a fast model makes the change: quick, but it knows nothing
  of your conversation.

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
    model = "haiku",
    tools = "Read,Edit",
    args = { "--no-session-persistence", "--strict-mcp-config", "--disable-slash-commands" },
    prompt = "...",     -- string.format template: path, lines, request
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
lazy.nvim installs it. They never run Claude Code: the terminal runs `cat`, and edits run
`tests/fixtures/fake-claude`. A test that
runs longer than `$TEST_LIMIT_MS` (default 5000) fails and stops the run.
