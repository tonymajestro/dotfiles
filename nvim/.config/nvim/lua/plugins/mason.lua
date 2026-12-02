return {
  "mason-org/mason-lspconfig.nvim",
  dependencies = {
    {
      "mason-org/mason.nvim",
      opts = {
        -- non-LSP tools; mason-lspconfig's ensure_installed only covers LSP servers
        ensure_installed = {
          "tree-sitter-cli", -- required by nvim-treesitter (main branch) to build parsers
        },
      },
      config = function(_, opts)
        require("mason").setup(opts)
        local registry = require("mason-registry")
        registry.refresh(function()
          for _, name in ipairs(opts.ensure_installed or {}) do
            local ok, pkg = pcall(registry.get_package, name)
            if ok and not pkg:is_installed() and not pkg:is_installing() then
              pkg:install()
            end
          end
        end)
      end,
    },
    "neovim/nvim-lspconfig",
  },
  opts = {
    ensure_installed = {
      "lua_ls",
      "vimls",
      "bashls",
      "ts_ls",
      "jdtls",
      "cssls",
      "eslint",
      "gopls",
      "html",
      "just",
      "pyright",
      "ruff",
      "yamlls"
    },
    automatic_enable = {
      exclude = { "jdtls" }
    }
  },
}
