-- TypeScript: TypeScript 7 removed tsserver.js, which ts_ls wraps, and has its
-- own language server instead (`tsc --lsp --stdio`). Use that server in
-- projects whose installed TypeScript is 7 or newer, and ts_ls everywhere else.

local lockfiles = { "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb", "bun.lock" }

local function project_root(bufnr)
  -- Lockfiles and .git have equal priority: the nearest one wins.
  return vim.fs.root(bufnr, { lockfiles, { ".git" } }) or vim.fn.getcwd()
end

-- True when the project has TypeScript 7+ installed in node_modules.
local function uses_ts7(root)
  local ok, lines = pcall(vim.fn.readfile, vim.fs.joinpath(root, "node_modules/typescript/package.json"))
  if not ok then
    return false
  end
  local decoded, pkg = pcall(vim.json.decode, table.concat(lines, "\n"))
  local version = decoded and pkg.version and vim.version.parse(pkg.version)
  return version ~= nil and version.major >= 7
end

vim.lsp.config("ts_ls", {
  root_dir = function(bufnr, on_dir)
    local root = project_root(bufnr)
    if not uses_ts7(root) then
      on_dir(root)
    end
  end,
})

vim.lsp.config("tsc", {
  -- Always run the project's own TypeScript, never one from $PATH.
  cmd = function(dispatchers, config)
    local bin = vim.fs.joinpath(config.root_dir, "node_modules/.bin/tsc")
    return vim.lsp.rpc.start({ bin, "--lsp", "--stdio" }, dispatchers)
  end,
  root_dir = function(bufnr, on_dir)
    local root = project_root(bufnr)
    if uses_ts7(root) then
      on_dir(root)
    end
  end,
})

-- mason-lspconfig enables ts_ls; tsc isn't a Mason package, so enable it here.
vim.lsp.enable("tsc")
