local parsers = {
  "bash",
  "c",
  "css",
  "diff",
  "fish",
  "go",
  "gomod",
  "gowork",
  "gosum",
  "html",
  "java",
  "javascript",
  "jsdoc",
  "json",
  "lua",
  "luadoc",
  "luap",
  "make",
  "markdown_inline",
  "markdown",
  "printf",
  "python",
  "query",
  "regex",
  "ruby",
  "toml",
  "tsx",
  "typescript",
  "vim",
  "vimdoc",
  "xml",
  "yaml",
}

return {
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  lazy = false, -- main branch does not support lazy-loading
  build = ":TSUpdate",
  -- mason.setup() puts tree-sitter-cli on PATH before parsers are installed
  dependencies = { "mason-org/mason.nvim" },
  config = function()
    -- async, no-op for parsers that are already installed
    require("nvim-treesitter").install(parsers)

    vim.api.nvim_create_autocmd("FileType", {
      group = vim.api.nvim_create_augroup("treesitter_start", { clear = true }),
      callback = function(args)
        -- pcall: silently skip filetypes without an installed parser
        if pcall(vim.treesitter.start, args.buf) then
          -- experimental on the main branch
          vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
        end
      end,
    })
  end,
}
