return {
  "folke/snacks.nvim",
  dependencies = "nvim-tree/nvim-web-devicons",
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
    },
    bigfile = { enabled = true },
    explorer = { enabled = true },
    input = {
      enabled = true,
      relative = "cursor"
    },
    picker = {
      enabled = true,
      layouts = {
        default = { layout = { width = 0.9, height = 0.9 } },
        vertical = { layout = { width = 0.9, height = 0.9 } },
      },
      win = {
        input = {
          keys = {
            ["<Esc>"] = { "close", mode = { "n", "i" } },
          },
        },
      },
      sources = {
        git_diff = {
          -- jump to the hunk's first changed line rather than the context lines above it
          transform = function(item)
            -- this also runs on the raw `git diff` output lines; only finished hunk items have pos + diff
            if not (item.pos and item.diff) then
              return
            end
            local offset, in_hunk = 0, false
            for _, l in ipairs(vim.split(item.diff or "", "\n", { plain = true })) do
              if in_hunk then
                if l == "" or l:sub(1, 1) == " " then
                  offset = offset + 1
                else
                  break
                end
              elseif l:find("^@@") then
                in_hunk = true
              end
            end
            item.pos = { item.pos[1] + offset, 0 }
          end,
        },
        git_status = {
          -- open the file at its first changed line, i.e. the first hunk the diff preview shows
          confirm = function(picker, item)
            picker:close()
            if not item then
              return
            end
            local line = 1
            -- mirror snacks' preview: new/untracked files preview the whole file, staged files show --cached
            if not item.status:find("^[A?]") then
              local cmd = { "git", "--no-pager", "diff", "--no-color", "--no-ext-diff", "-U0" }
              if item.status:find("[UAD][UAD]") then
                table.insert(cmd, "--cc")
              elseif item.status:sub(1, 1) ~= " " then
                table.insert(cmd, "--cached")
              end
              vim.list_extend(cmd, { "--", item.file })
              local diff = vim.system(cmd, { cwd = item.cwd, text = true }):wait().stdout or ""
              -- hunk header: @@ -old,len +new,len @@ (@@@ for combined diffs); take the first "+new"
              local first = diff:match("\n@@@? [^\n]-%+(%d+)")
              line = math.max(tonumber(first) or 1, 1)
            end
            vim.cmd.edit(vim.fn.fnameescape(vim.fs.joinpath(item.cwd, item.file)))
            pcall(vim.api.nvim_win_set_cursor, 0, { line, 0 })
            vim.cmd("normal! zz")
          end,
        },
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
        position = "current", -- open in the current window instead of a split
        wo = {
          signcolumn = "yes", -- left gutter when re-showing; first open is handled by the TermOpen autocmd
          winbar = "  %{get(b:, 'term_title', '')}", -- terminal title, indented to line up with the 2-column gutter
          -- snacks' default winhighlight, plus a darker gutter (TermGutter is defined in colors.lua)
          winhighlight = "Normal:SnacksNormal,NormalNC:SnacksNormalNC,WinBar:SnacksWinBar,WinBarNC:SnacksWinBarNC,"
            .. "FloatTitle:SnacksTitle,FloatFooter:SnacksFooter,WinSeparator:SnacksWinSeparator,SignColumn:TermGutter",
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
        Snacks.picker.smart({ multi = { "files" }, layout = select })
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
    { "<leader>gs", function() Snacks.picker.git_status() end,          desc = "Git Status (changed files)" },
    { "<leader>gd", function() Snacks.picker.git_diff() end,            desc = "Git Diff (individual changes)" },
    { "<leader>gl", function() Snacks.picker.git_log() end,             desc = "Git Log (all commits)" },
    { "<leader>gf", function() Snacks.picker.git_log_file() end,        desc = "Git Log (current file)" },
    { "<leader>gL", function() Snacks.picker.git_log_line() end,        desc = "Git Log (current line)" },
    { "<leader>gc", function() Snacks.picker.git_branches() end,        desc = "Git Branches (checkout)" },
    { "<leader>ff", function() Snacks.picker.files() end,               desc = "Find Files (cwd)", },
    { "<leader>.",  function() Snacks.scratch() end,                    desc = "Toggle Scratch Buffer" },
    {
      "<C-/>",
      function()
        -- the terminal replaces the current buffer, so "toggling off" means going back to the previous one,
        -- with the cursor and scroll position saved when the terminal was opened
        if vim.bo.buftype == "terminal" then
          -- detach the snacks terminal from this window first, the way Snacks.win:hide() does but without closing
          -- the window. otherwise snacks' fixbuf sees another buffer opening in "its" window, closes the window
          -- and reopens the file in a new one, which loses the cursor position
          local buf = vim.api.nvim_get_current_buf()
          for _, term in ipairs(Snacks.terminal.list()) do
            if term.buf == buf and term.win == vim.api.nvim_get_current_win() then
              if term.augroup then
                pcall(vim.api.nvim_del_augroup_by_id, term.augroup)
                term.augroup = nil
              end
              term.win = nil
              term.closed = true
            end
          end
          local ret = vim.w.term_return
          if ret and vim.api.nvim_buf_is_valid(ret.buf) then
            vim.cmd.buffer(ret.buf)
            vim.fn.winrestview(ret.view)
          else
            local alt = vim.fn.bufnr("#")
            if alt > 0 and vim.fn.buflisted(alt) == 1 then
              vim.cmd.buffer(alt)
            else
              vim.cmd.bprevious()
            end
          end
        else
          vim.w.term_return = { buf = vim.api.nvim_get_current_buf(), view = vim.fn.winsaveview() }
          Snacks.terminal.toggle()
        end
      end,
      desc = "Toggle Terminal",
      mode = { "n", "t" },
    },
    { "gd",         function() Snacks.picker.lsp_definitions() end,     desc = "Goto Definition" },
    { "gD",         function() Snacks.picker.lsp_declarations() end,    desc = "Goto Declaration" },
    { "gI",         function() Snacks.picker.lsp_implementations() end, desc = "Goto Implementation" },
    { "gr",         function() Snacks.picker.lsp_references() end,      desc = "Goto References",         nowait = true }
  },
}
