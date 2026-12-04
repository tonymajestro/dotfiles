local config = require("claude.config")

return {
  { "defaults", function()
    require("claude").setup()
    T.eq(config.options.terminal.cmd, "claude", "terminal.cmd")
    T.eq(config.options.terminal.position, "bottom", "terminal.position")
    T.eq(config.options.terminal.height, 0.4, "terminal.height")
    T.eq(config.options.terminal.close_keys, {}, "terminal.close_keys")
    T.eq(config.options.terminal.redraw_on_show, true, "terminal.redraw_on_show")
    T.eq(config.options.edit, nil, "no edit options")
  end },

  { "options merge into the defaults", function()
    require("claude").setup({ terminal = { position = "current" } })
    T.eq(config.options.terminal.position, "current", "terminal.position")
    T.eq(config.options.terminal.height, 0.4, "terminal.height kept")
    T.eq(config.options.terminal.cmd, "claude", "terminal.cmd kept")
  end },

  { "setup again starts from the defaults", function()
    require("claude").setup({ terminal = { height = 0.2 } })
    require("claude").setup()
    T.eq(config.options.terminal.height, 0.4, "terminal.height")
  end },
}
