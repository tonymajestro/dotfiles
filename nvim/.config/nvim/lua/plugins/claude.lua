-- Claude Code: the local plugin in claude.nvim/ (see its README). Kept as a plugin so it can move to its
-- own repository; this file holds the personal setup
return {
  dir = vim.fn.stdpath("config") .. "/claude.nvim",
  name = "claude.nvim",
  dependencies = { "folke/snacks.nvim" },
  opts = {
    terminal = {
      -- no args: Claude uses the "tui" from ~/.claude/settings.json (fullscreen), which keeps its own
      -- scrollback. The classic renderer ({ "--settings", '{"tui":"default"}' }) would leave the output
      -- scrollable in the terminal buffer, but draws its prompt a line off after the split is reopened
      -- (see redraw_on_show)
      -- auto mode: Claude decides which actions are safe enough to run without asking
      permission_mode = "auto",
      -- the default position (the keys below pass their own): "bottom", a split across the bottom, height
      -- a fraction of the editor (0.45 = 45%); "current", in place of the current buffer, like a new window
      position = "bottom",
      height = 0.45,
    },
  },
  -- <leader>cc: Claude Code in place of the current buffer, like a new window; <leader>co: in the bottom
  -- split. Same session either way: the other key moves it. On a selection: open Claude with a reference to
  -- the lines (@file#L10-20), highlighted green until Claude has answered the next prompt or the terminal
  -- is toggled. <C-'> does the same as <leader>cc, and also works inside a terminal: in Claude Code it
  -- closes it
  keys = {
    { "<C-'>", function() require("claude").toggle({ position = "current" }) end, desc = "Toggle Claude Code (window)", mode = { "n", "t" } },
    { "<C-'>", function() require("claude").send_selection({ position = "current" }) end, desc = "Ask Claude Code about selection (window)", mode = "x" },
    { "<leader>cc", function() require("claude").toggle({ position = "current" }) end, desc = "Open Claude Code (window)", mode = "n" },
    { "<leader>cc", function() require("claude").send_selection({ position = "current" }) end, desc = "Ask Claude Code about selection (window)", mode = "x" },
    { "<leader>co", function() require("claude").toggle({ position = "bottom" }) end, desc = "Open Claude Code (bottom split)", mode = "n" },
    { "<leader>co", function() require("claude").send_selection({ position = "bottom" }) end, desc = "Ask Claude Code about selection (bottom split)", mode = "x" },
  },
}
