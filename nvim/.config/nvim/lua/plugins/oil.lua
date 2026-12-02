return {
  "stevearc/oil.nvim",
  opts = {
    skip_confirm_for_simple_edits = true,
    float = {
      max_width = 0.5,
      max_height = 0.7
    },
    keymaps = {
      ["<BS>"] = { "actions.parent", mode = "n" },
      ["L"] = "actions.select",
    }
  }
}
