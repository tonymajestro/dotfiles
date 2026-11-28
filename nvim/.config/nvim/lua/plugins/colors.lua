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
          return {
            TermGutter = { bg = colors.mantle }, -- darker gutter in terminals (see snacks.lua)
          }
        end,
      })

      vim.cmd([[colorscheme catppuccin]])
    end
  },
}
