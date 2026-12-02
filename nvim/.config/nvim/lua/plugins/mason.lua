return {
  "mason-org/mason-lspconfig.nvim",
  dependencies = {
    {
      "mason-org/mason.nvim",
      opts = {
        -- non-LSP tools; mason-lspconfig's ensure_installed only covers LSP servers.
        -- package name -> executable, so a copy installed outside Mason can take precedence
        ensure_installed = {
          ["tree-sitter-cli"] = "tree-sitter", -- required by nvim-treesitter (main branch) to build parsers
        },
      },
      config = function(_, opts)
        -- look for each executable outside Mason before mason.setup() puts its bin dir first on PATH
        local mason_dir = vim.fn.stdpath("data") .. "/mason"
        local function outside_mason(exe)
          for dir in vim.gsplit(vim.env.PATH or "", ":", { plain = true }) do
            if dir ~= "" and not vim.startswith(vim.fs.normalize(dir), mason_dir) then
              if vim.fn.executable(dir .. "/" .. exe) == 1 then
                return dir .. "/" .. exe
              end
            end
          end
        end
        local system = {}
        for name, exe in pairs(opts.ensure_installed or {}) do
          system[name] = outside_mason(exe)
        end

        require("mason").setup(opts)
        local registry = require("mason-registry")
        registry.refresh(function()
          for name in pairs(opts.ensure_installed or {}) do
            local ok, pkg = pcall(registry.get_package, name)
            if ok then
              if system[name] then
                -- e.g. on Amazon Linux 2, where Mason's prebuilt tree-sitter needs a newer glibc and a
                -- locally built one is used instead; Mason's copy would shadow it, so remove it
                if pkg:is_installed() then
                  pkg:uninstall()
                end
              elseif not pkg:is_installed() and not pkg:is_installing() then
                pkg:install()
              end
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
