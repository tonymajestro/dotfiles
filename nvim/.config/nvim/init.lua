vim.g.mapleader = " "

-- optional machine-local setup (lua/work is gitignored), loaded before plugins so it can adjust PATH etc.
if vim.api.nvim_get_runtime_file("lua/work/init.lua", false)[1] then
  require("work")
end

require("config.lazy")
require("config.options")
require("config.keymaps")
require("config.autocommands")
require("config.lsp")
