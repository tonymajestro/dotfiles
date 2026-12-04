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
      -- "bottom": a split across the bottom, height a fraction of the editor (0.45 = 45%);
      -- "current": in place of the current buffer, like a new window
      position = "bottom",
      height = 0.45,
    },
  },
  keys = {
    { "<leader>cc", function() require("claude").toggle() end, desc = "Open Claude Code", mode = "n" },
    -- on a selection: open Claude with a reference to the lines (@file#L10-20), highlighted green until
    -- Claude has answered the next prompt or the terminal is toggled
    { "<leader>cc", function() require("claude").send_selection() end, desc = "Ask Claude Code about selection", mode = "x" },
  },
}
