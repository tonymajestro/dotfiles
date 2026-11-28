-- git change markers in the sign column (catppuccin's auto_integrations themes these)
return {
  "lewis6991/gitsigns.nvim",
  event = { "BufReadPre", "BufNewFile" },
  opts = {
    linehl = true, -- also tint the background of added/changed lines (colors in colors.lua)
  },
}
