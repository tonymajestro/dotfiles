return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000,
    config = function()
      require("catppuccin").setup({
        background = {
          light = "latte",
          dark = "macchiato",
        },
        no_italic = true,
        auto_integrations = true,
        custom_highlights = function(colors)
          local blend = require("catppuccin.utils.colors").blend
          return {
            TermGutter = { bg = colors.mantle }, -- darker gutter in terminals (see snacks.lua)
            GitSignsAddLn = { bg = blend(colors.green, colors.base, 0.18) },
            GitSignsChangeLn = { bg = blend(colors.yellow, colors.base, 0.18) },
          }
        end,
      })

      vim.cmd([[colorscheme catppuccin]])
    end
  },
}
