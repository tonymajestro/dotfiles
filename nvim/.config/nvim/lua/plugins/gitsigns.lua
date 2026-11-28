-- git change markers in the sign column (catppuccin's auto_integrations themes these)
return {
  "lewis6991/gitsigns.nvim",
  event = { "BufReadPre", "BufNewFile" },
  opts = {},
}
