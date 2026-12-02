vim.bo.shiftwidth = 2
vim.bo.tabstop = 2

-- same root detection as lspconfig: multi-module markers win over single-module ones
local root = vim.fs.root(0, {
  { "mvnw", "gradlew", "settings.gradle", "settings.gradle.kts", ".git" },
  { "pom.xml", "build.gradle", "build.gradle.kts", "build.xml" },
}) or vim.fs.dirname(vim.api.nvim_buf_get_name(0))

local jdks = require("config.jdks").get()

local config = {
  root_dir = root,
  capabilities = require("blink.cmp").get_lsp_capabilities(),
  settings = {
    java = {
      -- map each project's target (e.g. JavaSE-17 from the build or .classpath) to an installed JDK,
      -- so diagnostics and completion match the Java version the project uses
      configuration = { runtimes = jdks.runtimes },
    },
  },
}

-- optional machine-local overrides (lua/work is gitignored), e.g. a different root_dir or init_options
if vim.api.nvim_get_runtime_file("lua/work/jdtls.lua", false)[1] then
  config = require("work.jdtls")(config) or config
end

-- one jdtls data dir per project root, keyed by full path so same-named projects don't share an index
local data_dir = vim.fn.stdpath("cache") .. "/jdtls/workspace/" .. vim.fn.fnamemodify(config.root_dir, ":p:h"):gsub("/", "%%")
config.cmd = { "jdtls", "-data", data_dir }
local lombok = vim.fn.expand("$MASON/share/jdtls/lombok.jar")
if vim.uv.fs_stat(lombok) then
  table.insert(config.cmd, "--jvm-arg=-javaagent:" .. lombok)
end
-- jdtls itself needs a recent JDK (1.63 needs 25), independent of what the project targets
if jdks.newest then
  table.insert(config.cmd, "--java-executable=" .. jdks.newest.path .. "/bin/java")
end

require("jdtls").start_or_attach(config)

vim.keymap.set("n", "<leader>co", require("jdtls").organize_imports, { buffer = 0, desc = "Organize Imports" })
