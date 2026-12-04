local config = require("claude.config")

return {
  { "defaults", function()
    require("claude").setup()
    T.eq(config.options.terminal.cmd, "claude", "terminal.cmd")
    T.eq(config.options.terminal.position, "bottom", "terminal.position")
    T.eq(config.options.terminal.height, 0.3, "terminal.height")
    T.eq(config.options.terminal.close_keys, {}, "terminal.close_keys")
    T.eq(config.options.edit.model, "haiku", "edit.model")
    T.eq(config.options.edit.input.position, "line", "edit.input.position")
  end },

  { "options merge into the defaults", function()
    require("claude").setup({ edit = { input = { position = "bottom" } } })
    T.eq(config.options.edit.input.position, "bottom", "edit.input.position")
    T.eq(config.options.edit.input.title, "claude", "edit.input.title kept")
    T.eq(config.options.edit.input.min_width, 40, "edit.input.min_width kept")
  end },

  { "setup again starts from the defaults", function()
    require("claude").setup({ edit = { model = "sonnet" } })
    require("claude").setup()
    T.eq(config.options.edit.model, "haiku", "edit.model")
  end },

  { "defines the ClaudeEditLines highlight", function()
    require("claude").setup()
    local hl = vim.api.nvim_get_hl(0, { name = "ClaudeEditLines" })
    T.ok(hl.bg ~= nil or hl.link ~= nil, "ClaudeEditLines has a background or a link")
  end },
}
