-- Terminal toggling lives in config/terminal.lua, Claude Code helpers in config/claude.lua.

-- git root of the current buffer's file (or of the cwd for buffers without one), so the git pickers
-- work when Neovim was started outside the repo, e.g. in a parent directory of several repos
local function git_root()
  local name = vim.api.nvim_buf_get_name(0):gsub("^oil://", "") -- oil buffers: oil:///path/to/dir/
  local path = name ~= "" and vim.uv.fs_stat(name) and name or vim.uv.cwd()
  return Snacks.git.get_root(path) or vim.uv.cwd()
end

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

-- layout for the git pickers (<leader>g...): the "git" layout defined below, or snacks' vertical
-- layout on narrow screens, the same switch snacks makes for its default layout
local git_layout = {
  preset = function()
    return vim.o.columns >= 120 and "git" or "vertical"
  end,
}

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
      -- moving past the first or last item stays put instead of wrapping around to the other end
      layout = { cycle = false },
      -- the default picker layouts open full screen. pickers with their own layout are unaffected:
      -- <leader><space> passes a custom one, <leader>/ (lines) uses ivy, the explorer uses sidebar
      layouts = {
        default = { fullscreen = true },
        vertical = { fullscreen = true },
        -- the default layout with a narrower list: 30% list, 70% preview (used by the git pickers below)
        git = {
          layout = {
            box = "horizontal",
            fullscreen = true,
            {
              box = "vertical",
              border = true,
              title = "{title} {live} {flags}",
              { win = "input", height = 1, border = "bottom" },
              { win = "list", border = "none" },
            },
            { win = "preview", title = "{preview}", border = true, width = 0.7 },
          },
        },
        -- git log pickers: commit list on top (full width, so more of each message fits), preview below at
        -- 70% of the height
        git_log = {
          layout = {
            box = "vertical",
            fullscreen = true,
            {
              box = "vertical",
              border = true,
              title = "{title} {live} {flags}",
              { win = "input", height = 1, border = "bottom" },
              { win = "list", border = "none" },
            },
            { win = "preview", title = "{preview}", border = true, height = 0.7 },
          },
        },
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
        git_log = { layout = "git_log" },
        git_log_file = { layout = "git_log" },
        git_log_line = { layout = "git_log" },
        git_branches = { layout = git_layout },
        git_diff = {
          layout = git_layout,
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
          layout = git_layout,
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
        position = "current", -- open in the current window instead of a split (see the <C-/> keymap below)
        wo = {
          -- no left gutter. set explicitly: the terminal reuses the current window, which may have one
          signcolumn = "no",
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
    { "<leader>gs", function() Snacks.picker.git_status({ cwd = git_root() }) end, desc = "Git Status (changed files)" },
    { "<leader>gd", function() Snacks.picker.git_diff({ cwd = git_root() }) end, desc = "Git Diff (individual changes)" },
    {
      "<leader>gh",
      function()
        -- the changes made by the current commit (HEAD~1 -> HEAD), one entry per hunk like <leader>gd.
        -- staged = false keeps snacks from adding a second "git diff --cached" pass; staging and
        -- restoring are turned off because these hunks are already committed
        -- the commit's header (hash, author, date, message), shown above each hunk like <leader>gl does
        local root = git_root()
        local header = vim.fn.system({
          "git", "-C", root, "--no-pager", "show", "--no-patch", "--no-color", "--no-show-signature", "--format=medium", "HEAD",
        })
        if vim.v.shell_error ~= 0 then
          header = nil
        end
        -- a root commit (or the oldest commit of a shallow clone) has no HEAD~1: diff it against git's
        -- empty tree instead, so the whole commit shows as additions
        vim.fn.system({ "git", "-C", root, "rev-parse", "--verify", "--quiet", "HEAD~1^{commit}" })
        local base = vim.v.shell_error == 0 and "HEAD~1" or "4b825dc642cb6eb9a060e54bf8d69288fbee4904"
        Snacks.picker.git_diff({
          title = "Git Diff (current commit)",
          cwd = root,
          cmd_args = { base, "HEAD" },
          staged = false,
          win = { input = { keys = { ["<Tab>"] = false, ["<c-r>"] = false } } },
          -- snacks' diff renderer draws a "commit <hash>" block before the diff as a commit header
          preview = function(ctx)
            local diff = ctx.item.diff
            if header and diff then
              ctx.item.diff = header .. "\n" .. diff
            end
            local ok, err = pcall(Snacks.picker.preview.diff, ctx)
            ctx.item.diff = diff
            if not ok then
              error(err)
            end
          end,
        })
      end,
      desc = "Git Diff (current commit)",
    },
    {
      "<leader>gl",
      function()
        -- every commit on every branch and tag, not just HEAD's ancestors, so checking out an older
        -- commit doesn't hide the newer ones. stashes are left out (--exclude must come before --all)
        local root = git_root()
        local head = vim.trim(vim.fn.system({ "git", "-C", root, "rev-parse", "HEAD" }))
        local has_head = vim.v.shell_error == 0
        Snacks.picker.git_log({
          cwd = root,
          cmd_args = { "--exclude=refs/stash", "--all" },
          -- start with the cursor on the checked-out commit (HEAD) once the log has loaded
          on_show = function(picker)
            if not has_head then
              return
            end
            local function select_head()
              if picker.closed then
                return
              end
              if picker:is_active() then
                return vim.defer_fn(select_head, 30)
              end
              for idx, item in ipairs(picker:items()) do
                if item.commit and head:sub(1, #item.commit) == item.commit then
                  picker.list:view(idx)
                  return
                end
              end
            end
            select_head()
          end,
        })
      end,
      desc = "Git Log (all commits)",
    },
    { "<leader>gf", function() Snacks.picker.git_log_file({ cwd = git_root() }) end, desc = "Git Log (current file)" },
    {
      "<leader>gb",
      function()
        -- commits that changed the line under the cursor, like stepping back through git blame. Each preview
        -- shows how that line changed in the commit (git log -L), not the commit's whole diff.
        local root = git_root()
        local file = vim.api.nvim_buf_get_name(0)
        local line = vim.api.nvim_win_get_cursor(0)[1]
        local rel = vim.fs.relpath(root, file) or file
        -- one pass over the line's history: a NUL-prefixed short hash, then the commit header and line diff
        local log = vim.system({
          "git", "-C", root, "log", "--no-color", "--no-show-signature",
          "--format=%x00%h%ncommit %H%nAuthor: %an <%ae>%nDate:   %ad%n%n%w(0,4,4)%B",
          "-L", line .. ",+1:" .. rel,
        }, { text = true }):wait()
        local diffs = {}
        for chunk in (log.stdout or ""):gmatch("%z([^%z]*)") do
          local hash, diff = chunk:match("^(%x+)\n(.*)$")
          if hash then
            diffs[hash] = diff
          end
        end
        local function diff_for(commit)
          if diffs[commit] then
            return diffs[commit]
          end
          -- the picker's and this log's abbreviated hashes can differ in length
          for hash, diff in pairs(diffs) do
            if vim.startswith(hash, commit) or vim.startswith(commit, hash) then
              return diff
            end
          end
        end
        Snacks.picker.git_log_line({
          cwd = root,
          preview = function(ctx)
            local diff = ctx.item.commit and diff_for(ctx.item.commit)
            if not diff then
              return Snacks.picker.preview.git_show(ctx)
            end
            ctx.item.diff = diff
            local ok, err = pcall(Snacks.picker.preview.diff, ctx)
            ctx.item.diff = nil
            if not ok then
              error(err)
            end
          end,
        })
      end,
      desc = "Git Log (current line, blame-style)",
    },
    { "<leader>gc", function() Snacks.picker.git_branches({ cwd = git_root() }) end, desc = "Git Branches (checkout)" },
    { "<leader>ff", function() Snacks.picker.files() end,               desc = "Find Files (cwd)", },
    { "<leader>.",  function() Snacks.scratch() end,                    desc = "Toggle Scratch Buffer" },
    { "<C-/>",      function() require("config.terminal").toggle() end,     desc = "Toggle Terminal",                 mode = { "n", "t" } },
    { "<C-.>",      function() require("config.claude").toggle() end,       desc = "Toggle Claude Code",              mode = { "n", "t" } },
    { "<C-.>",      function() require("config.claude").send_selection() end, desc = "Ask Claude Code about selection", mode = "x" },
    { "gd",         function() Snacks.picker.lsp_definitions() end,     desc = "Goto Definition" },
    { "gD",         function() Snacks.picker.lsp_declarations() end,    desc = "Goto Declaration" },
    { "gI",         function() Snacks.picker.lsp_implementations() end, desc = "Goto Implementation" },
    { "gr",         function() Snacks.picker.lsp_references() end,      desc = "Goto References",         nowait = true }
  },
}
