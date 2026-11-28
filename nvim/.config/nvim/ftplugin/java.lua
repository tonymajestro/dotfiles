vim.bo.shiftwidth = 2
vim.bo.tabstop = 2

-- same root detection as lspconfig: multi-module markers win over single-module ones
local root = vim.fs.root(0, {
  { "mvnw", "gradlew", "settings.gradle", "settings.gradle.kts", ".git" },
  { "pom.xml", "build.gradle", "build.gradle.kts", "build.xml" },
}) or vim.fs.dirname(vim.api.nvim_buf_get_name(0))

local cmd = { "jdtls", "-data", vim.fn.stdpath("cache") .. "/jdtls/workspace/" .. vim.fn.fnamemodify(root, ":t") }
local lombok = vim.fn.expand("$MASON/share/jdtls/lombok.jar")
if vim.uv.fs_stat(lombok) then
  table.insert(cmd, "--jvm-arg=-javaagent:" .. lombok)
end

require("jdtls").start_or_attach({
  cmd = cmd,
  root_dir = root,
  capabilities = require("blink.cmp").get_lsp_capabilities(),
})

vim.keymap.set("n", "<leader>co", require("jdtls").organize_imports, { buffer = 0, desc = "Organize Imports" })
