-- cursor movement
vim.keymap.set("n", "<C-j>", "4j", { desc = "Move cursor down 4 lines in normal mode" })
vim.keymap.set("n", "<C-k>", "4k", { desc = "Move cursor up 4 lines in normal mode" })
vim.keymap.set("v", "<C-j>", "4j", { desc = "Move cursor up 4 lines in visual mode" })
vim.keymap.set("v", "<C-k>", "4k", { desc = "Move cursor up 4 lines in visual mode" })
vim.keymap.set("i", "<C-a>", "<Home>", { desc = "Move cursor to beginning of line in insert mode " })
vim.keymap.set("i", "<C-e>", "<End>", { desc = "Move cursor to end of line in insert mode" })

-- map kj to escape
vim.keymap.set("i", "kj", "<esc>")

-- visual repeat
vim.keymap.set("v", ".", ":normal .<cr>")

-- ignore q:
vim.keymap.set("n", "q:", "<NOP>", { noremap = true, silent = true, desc = "Command history" })

-- visual line
vim.keymap.set("n", "vv", "V")
vim.keymap.set("v", "q", "<Esc>")

-- buffer and windows
vim.keymap.set("n", "<leader>w", "<cmd>w<cr>", { desc = "Write buffers" })
vim.keymap.set("n", "<leader>W", "<cmd>wa<cr>", { desc = "Write all buffers" })
vim.keymap.set("n", "<leader>q", "<cmd>q<cr>", { desc = "Quit Neovim" })
vim.keymap.set("n", "<leader>Q", "<cmd>qa!<cr>", { desc = "Quit Neovim without saving" })
vim.keymap.set("n", "<leader>bd", "<cmd>bd<cr>", { desc = "Close current buffer" })
vim.keymap.set("n", "<leader>bb", "<cmd>e #<cr>", { desc = "Switch to Other Buffer" })
vim.keymap.set("n", "<S-h>", "<cmd>bprevious<cr>", { desc = "Prev Buffer" })
vim.keymap.set("n", "<S-l>", "<cmd>bnext<cr>", { desc = "Next Buffer" })

-- marks
vim.keymap.set("n", "<leader>1", "'1", { desc = "Go to first mark" })
vim.keymap.set("n", "<leader>2", "'2", { desc = "Go to second mark" })
vim.keymap.set("n", "<leader>3", "'3", { desc = "Go to third mark" })
vim.keymap.set("n", "<leader>4", "'4", { desc = "Go to fourth mark" })
vim.keymap.set("n", "<leader>5", "'5", { desc = "Go to fifth mark" })

-- lsp
vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, { desc = "[C]ode [A]ctions" })
vim.keymap.set("n", "<leader>cr", vim.lsp.buf.rename, { desc = "Rename" })
vim.keymap.set({ "n", "v" }, "<leader>cf", vim.lsp.buf.format, { desc = "Format code" })
vim.keymap.set("n", "K", vim.lsp.buf.hover, { desc = "Hover" })

-- diagnostics
vim.keymap.set("n", "<leader>K", function() vim.diagnostic.open_float() end, { desc = "Open diagnostics for line in floating window" })
vim.keymap.set('n', '<leader>dt', function() vim.diagnostic.enable(not vim.diagnostic.is_enabled()) end, { desc = 'Toggle diagnostics' })

-- oil
vim.keymap.set("n", "<leader>o", "<cmd>Oil --float<cr>", { desc = "Open [O]il.nvim" })

-- lazy
vim.keymap.set("n", "<leader>l", "<cmd>Lazy<cr>", { desc = "Open [L]azy.nvim" })

-- mason
vim.keymap.set("n", "<leader>m", "<cmd>Mason<cr>", { desc = "Open [M]ason.nvim" })

-- clear highlight on escape
vim.keymap.set("n", "<esc>", "<cmd>nohlsearch<CR>")

-- toggle qflist
vim.keymap.set("n", "<leader>cl",
  function()
    if vim.fn.getqflist({ winid = 0 }).winid ~= 0 then
      vim.cmd("cclose")
    else
      vim.cmd("copen")
    end
  end,
  { desc = "Open quickfix list" })

-- restart Neovim (:restart, Neovim 0.12+): saves the session, quits and reopens it. Refuses while files
-- have unsaved changes; otherwise quits with qall! so running terminal jobs (e.g. Claude Code) don't
-- block it. They're closed and come back when toggled again
vim.keymap.set("n", "<leader>r", function()
  local unsaved = vim.tbl_filter(function(b)
    return vim.bo[b].modified and vim.bo[b].buftype == "" and vim.api.nvim_buf_get_name(b) ~= ""
  end, vim.api.nvim_list_bufs())
  if #unsaved > 0 then
    local names = vim.tbl_map(function(b)
      return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":.")
    end, unsaved)
    vim.notify("Save first, unsaved changes in: " .. table.concat(names, ", "), vim.log.levels.WARN)
    return
  end
  vim.cmd("restart +qall!")
end, { desc = "Restart Neovim" })

-- <C-o> / <C-i> skip jumplist entries in terminal buffers (the shell, Claude Code), going straight to the
-- nearest file location back / forward. When there are only terminals that way they do nothing
local function jump_skipping_terminals(forward)
  local jumps, pos = unpack(vim.fn.getjumplist())
  -- pos is the current entry's 0-based index: jumps[pos] (1-based) is the one <C-o> goes to first,
  -- jumps[pos + 2] the one <C-i> goes to first
  local first, last, step = pos, 1, -1
  if forward then
    first, last, step = pos + 2, #jumps, 1
  end
  for i = first, last, step do
    local buf = jumps[i].bufnr
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype ~= "terminal" then
      local count = math.abs(i - first) + 1
      return vim.cmd("normal! " .. count .. vim.keycode(forward and "<C-i>" or "<C-o>"))
    end
  end
end
vim.keymap.set("n", "<C-o>", function() jump_skipping_terminals(false) end, { desc = "Jump back (skipping terminals)" })
-- also <Tab>: most terminals send the same key for both
vim.keymap.set("n", "<C-i>", function() jump_skipping_terminals(true) end, { desc = "Jump forward (skipping terminals)" })
