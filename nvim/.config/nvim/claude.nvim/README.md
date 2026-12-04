# claude.nvim

Claude Code in Neovim:

- **Terminal**: toggle an interactive Claude Code session in a terminal. It continues the most recent
  conversation in the working directory.
- **Send selection**: open the session with a reference to the selected lines, like `@lua/foo.lua#L10-20`,
  typed into Claude's prompt.

## Requirements

- Neovim 0.11+
- [Claude Code](https://claude.com/claude-code) (`claude` on your `PATH`)
- [snacks.nvim](https://github.com/folke/snacks.nvim) (its terminal)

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
    height = 0.4,       -- "bottom" only: fraction of the editor (0.4 = 40%) or a number of lines
    toggle = nil,       -- function(cmd) -> terminal, created, for full control (overrides position/height)
    close_keys = {},    -- keys that close the terminal, e.g. { "<Esc><Esc>" }; Claude no longer receives them
    redraw_on_show = true, -- send <C-l> when the terminal is shown again, so Claude redraws its prompt
    highlight_selection = true, -- send_selection: highlight the lines until Claude answers or the terminal toggles
    reload = true,      -- while the terminal runs, reload open files Claude changes (needs 'autoread', on by default)
  },
}
```

## API

| Function | |
|---|---|
| `require("claude").toggle()` | Show or hide the Claude Code terminal |
| `require("claude").send_selection()` | Open the terminal with a reference to the selected lines |
| `require("claude").is_terminal(buf)` | Whether a buffer is the Claude Code terminal |
| `require("claude").session(buf)` | The session running in a terminal buffer (`name`, `status`, ...), or `nil` |
`is_terminal` and `session` are useful for a status line.

## Highlights

| Group | |
|---|---|
| `ClaudeSelection` | Lines sent with `send_selection()`, until Claude has answered the next prompt or the terminal is toggled. Links to `DiffAdd` |

## Tests

From the plugin folder:

```sh
nvim --headless --clean -l tests/run.lua           # everything
nvim --headless --clean -l tests/run.lua "terminal_spec" # tests whose "file: name" contains the text
```

The tests run against a clean Neovim with snacks.nvim's defaults, found at `$SNACKS_PATH` or where
lazy.nvim installs it. They never run Claude Code: the terminal runs `cat`. A test that runs longer than `$TEST_LIMIT_MS` (default 5000) fails and stops the run.
