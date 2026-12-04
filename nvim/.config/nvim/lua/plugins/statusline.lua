-- true when the current buffer is the Claude Code terminal (buffer name "term://<cwd>//<pid>:claude ...")
local function in_claude()
  return vim.bo.buftype == "terminal" and vim.api.nvim_buf_get_name(0):match("//%d+:claude") ~= nil
end

-- the name of the Claude Code session running in the current terminal buffer, or nil when unknown
local function claude_session_name()
  local session = require("config.claude").session(0)
  return session and session.name ~= "" and session.name or nil
end

-- in the Claude Code terminal, color the mode and filename sections red; elsewhere keep the theme's colors
local function claude_color(section)
  return function()
    if not in_claude() then
      return nil
    end
    local c = require("catppuccin.palettes").get_palette()
    if section == "a" then
      return { fg = c.base, bg = c.red, gui = "bold" }
    end
    return { fg = c.red } -- background comes from the theme
  end
end

return {
  "nvim-lualine/lualine.nvim",
  event = "VeryLazy",
  opts = {
    options = {
      section_separators = '',
      component_separators = '',
      theme = "catppuccin-nvim",
      globalstatus = vim.o.laststatus == 2,
    },
    sections = {
      lualine_a = {
        {
          "mode",
          color = claude_color("a"),
          -- show "CLAUDE" instead of the mode name in the Claude Code terminal
          fmt = function(str)
            return in_claude() and "CLAUDE" or str
          end,
        },
      },
      lualine_b = {
        {
          "filename",
          color = claude_color("b"),
          -- in the Claude Code terminal show the session name; other terminal buffers are named
          -- "term://<cwd>//<pid>:<command>": show just the program, e.g. "80507:/bin/zsh [-]" becomes "zsh [-]"
          fmt = function(str)
            if vim.bo.buftype ~= "terminal" then
              return str
            end
            if in_claude() then
              return claude_session_name() or "claude"
            end
            local program = str:match("^%d+:(%S+)")
            if not program then
              return str
            end
            return vim.fn.fnamemodify(program, ":t") .. (str:match("%s%[[^%]]*%]$") or "")
          end,
        },
      },
      lualine_c = {},
      lualine_x = {},
      lualine_y = { "progress" },
      lualine_z = { "location" },
    }
  },
}
