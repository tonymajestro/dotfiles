-- Claude Code lives in the local plugin claude.nvim/ (set up in plugins/claude.lua), and the git pickers
-- (<leader>g...) in plugins/snacks-git.lua.

-- scroll the picker's preview window by a quarter of its height
local function preview_scroll(picker, up)
  local win = picker.preview.win
  if not win:valid() then
    return
  end
  local lines = math.max(1, math.floor(vim.api.nvim_win_get_height(win.win) / 4))
  vim.api.nvim_win_call(win.win, function()
    vim.cmd(("normal! %d%s"):format(lines, vim.keycode(up and "<c-y>" or "<c-e>")))
  end)
end

-- closes the terminal you're in (<C-/> or <C-;>): the Claude Code terminal (through claude.nvim) or the
-- shell. outside a terminal it does nothing; <leader>t opens the shell, <leader>cc or <leader>co Claude Code
local function close_terminal()
  if vim.bo.buftype ~= "terminal" then
    return
  end
  if require("claude").is_terminal(0) then
    return require("claude").close()
  end
  -- the shell: go back to the buffer it replaced (hiding it would close the window)
  local term = Snacks.terminal.get(nil, { create = false })
  if term and term.buf == vim.api.nvim_get_current_buf() then
    require("config.terminal").toggle()
  end
end

return {
  "folke/snacks.nvim",
  dependencies = "nvim-tree/nvim-web-devicons",
  init = function()
    -- record file visits for the pickers' frecency ranking (<leader><space>) from startup. snacks only
    -- starts recording when a picker first opens, so files opened before that went uncounted.
    -- requiring the module makes lazy.nvim load snacks
    vim.api.nvim_create_autocmd("UIEnter", {
      once = true,
      callback = function()
        require("snacks.picker.core.frecency").setup()
      end,
    })
  end,
  opts = {
    styles = {
      input = {
        relative = "cursor",
        width = 40,
        row = -3,
        col = -1,
        keys = {
          i_esc = { "<esc>", { "cancel" }, mode = "i", expr = true },
        }
      },
      -- shell and Claude Code terminals: <C-u> while typing leaves terminal mode and scrolls up half a page
      -- (the program no longer gets <C-u>). Once scrolled back, <C-u>/<C-d> are the usual normal-mode
      -- scrolls; <C-d> while typing still reaches the program (EOF). Press i to type again.
      terminal = {
        keys = {
          term_scroll_up = { "<c-u>", "<c-\\><c-n><c-u>", mode = "t", expr = true, desc = "Scroll up" },
        },
      },
    },
    bigfile = { enabled = true },
    explorer = { enabled = true },
    input = {
      enabled = true,
      relative = "cursor"
    },
    picker = {
      enabled = true,
      -- moving past the first or last item stays put instead of wrapping around to the other end
      layout = { cycle = false },
      -- the default picker layouts open full screen. pickers with their own layout are unaffected:
      -- <leader><space> passes a custom one, <leader>/ (lines) uses ivy, the explorer uses sidebar
      layouts = {
        default = { fullscreen = true },
        vertical = { fullscreen = true },
      },
      -- scroll the preview a quarter of its height per keypress (snacks scrolls by 'scroll', half the height)
      actions = {
        preview_scroll_down = function(picker) preview_scroll(picker, false) end,
        preview_scroll_up = function(picker) preview_scroll(picker, true) end,
      },
      win = {
        input = {
          keys = {
            ["<Esc>"] = { "close", mode = { "n", "i" } },
            -- scroll the preview instead of the list (snacks defaults these to list_scroll_*)
            ["<c-d>"] = { "preview_scroll_down", mode = { "n", "i" } },
            ["<c-u>"] = { "preview_scroll_up", mode = { "n", "i" } },
          },
        },
        list = {
          keys = {
            ["<c-d>"] = "preview_scroll_down",
            ["<c-u>"] = "preview_scroll_up",
          },
        },
      },
      sources = {
        explorer = {
          auto_close = true,
          follow_file = true,
          hidden = true,
          actions = {
            recursive_toggle = function(picker, item)
              local Actions = require("snacks.explorer.actions")
              local Tree = require("snacks.explorer.tree")

              local get_children = function(node)
                local children = {}
                for _, child in pairs(node.children) do
                  table.insert(children, child)
                end
                return children
              end

              local refresh = function()
                Actions.update(picker, { refresh = true })
              end

              local function toggle_recursive(node)
                Tree:toggle(node.path)
                refresh()
                vim.schedule(function()
                  local children = get_children(node)
                  if #children ~= 1 then
                    return
                  end
                  local child = children[1]
                  if not child.dir then
                    return
                  end
                  toggle_recursive(child)
                end)
              end

              local node = Tree:node(item.file)
              if not node then
                return
              end

              if node.dir then
                toggle_recursive(node)
              else
                picker:action("confirm")
              end
            end,
          },
          win = {
            list = {
              keys = {
                ["<CR>"] = "recursive_toggle",
              },
            },
          },
        },
      },
    },
    terminal = {
      enabled = true,
      win = {
        position = "current", -- replace the buffer in the current window (see config/terminal.lua)
        wo = {
          signcolumn = "no", -- no left gutter

          winbar = "", -- no title bar: the shell prompt already shows the folder (unset, snacks adds "1: <title>")
        },
      },
    },
    scratch = { enabled = true },
  },
  keys = {
    { "<leader>e",  function() Snacks.explorer() end,     desc = "Explorer Snacks (root dir)", },
    {
      "<leader><space>",
      function()
        local select = {
          preview = false,
          layout = {
            backdrop = false,
            width = 0.5,
            min_width = 80,
            height = 0.4,
            min_height = 10,
            box = "vertical",
            border = "rounded",
            title = " Files ",
            title_pos = "center",
            { win = "input",   height = 1,          border = "bottom" },
            { win = "list",    border = "none" },
            { win = "preview", title = "{preview}", height = 0.4,     border = "top" },
          },
        }
        -- files in the current folder. Before typing, most recently used first: open buffers (by last
        -- use, not the current one), then recently opened files, then the rest. While typing, matches
        -- are also ranked by how often and how recently each file was opened (frecency)
        Snacks.picker.smart({
          multi = { { source = "buffers", current = false }, "recent", "files" },
          filter = { cwd = true },
          matcher = { sort_empty = false }, -- keep that most-recent-first order until something is typed
          layout = select,
        })
      end,
      desc = "Find Files (cwd)",
    },
    { "<leader>ff", function() Snacks.picker.files() end, desc = "Find Files (cwd)", },
    { "<leader>sg", function() Snacks.picker.grep() end, desc = "Grep" },
    { "<leader>sw", function() Snacks.picker.grep_word() end, desc = "Grep" },
    { "<leader>/",  function() Snacks.picker.lines() end,               desc = "Buffer Lines" },
    { "<leader>sh", function() Snacks.picker.help() end,                desc = "Help Pages" },
    { "<leader>ss", function() Snacks.picker.lsp_symbols() end,         desc = "LSP Symbols", },
    { "<leader>sk", function() Snacks.picker.keymaps() end,             desc = "Keymaps" },
    { "<leader>sr", function() require("snacks.picker").resume() end,   desc = "Resume snacks picker" },
    { "<leader>.",  function() Snacks.scratch() end,                    desc = "Toggle Scratch Buffer" },
    { "<C-/>",      close_terminal,                                     desc = "Close Terminal",          mode = { "n", "t" } },
    { "<C-;>",      close_terminal,                                     desc = "Close Terminal",          mode = { "n", "t" } },
    { "<leader>t",  function() require("config.terminal").toggle() end, desc = "Toggle Terminal (current window)" },
    { "gd",         function() Snacks.picker.lsp_definitions() end,     desc = "Goto Definition" },
    { "gD",         function() Snacks.picker.lsp_declarations() end,    desc = "Goto Declaration" },
    { "gI",         function() Snacks.picker.lsp_implementations() end, desc = "Goto Implementation" },
    { "gr",         function() Snacks.picker.lsp_references() end,      desc = "Goto References",         nowait = true }
  },
}
