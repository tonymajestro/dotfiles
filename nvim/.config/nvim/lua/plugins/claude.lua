-- Claude Code: the local plugin in claude.nvim/ (see its README). Kept as a plugin so it can move to its
-- own repository; this file holds the personal setup
return {
  dir = vim.fn.stdpath("config") .. "/claude.nvim",
  name = "claude.nvim",
  dependencies = { "folke/snacks.nvim" },
  opts = {
    terminal = {
      -- the classic renderer: fullscreen (the user setting) draws on the alternate screen and keeps its
      -- own scrollback, so the terminal buffer would hold just the current screen and <C-u>, search and
      -- yank couldn't reach earlier output
      args = { "--settings", '{"tui":"default"}' },
      -- auto mode: Claude decides which actions are safe enough to run without asking
      permission_mode = "auto",
      -- open in the current window like the shell terminal, switching between them (config/terminal.lua).
      -- this overrides the plugin's position option; without it, position = "current" is the closest
      toggle = function(cmd)
        return require("config.terminal").toggle(cmd)
      end,
    },
    edit = {
      -- the input box (<leader>co, <leader>cc on a selection) runs a short-lived haiku process: a few
      -- seconds per edit, without the conversation's context
      -- the input opens just above the line, or the selection's first line ("bottom": across the bottom
      -- of the screen)
      input = { position = "line" },
    },
  },
  keys = {
    -- <C-/> closes the Claude terminal again (plugins/snacks.lua); <Esc> goes to Claude
    { "<leader>cc", function() require("claude").toggle() end,         desc = "Open Claude Code",                    mode = "n" },
    { "<leader>cc", function() require("claude").edit() end,           desc = "Ask Claude to change selection",      mode = "x" },
    { "<leader>co", function() require("claude").edit() end,           desc = "Ask Claude to change line/selection", mode = { "n", "x" } },
  },
}
