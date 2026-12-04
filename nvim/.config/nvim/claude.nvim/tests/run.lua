-- Test runner for claude.nvim. From the plugin folder:
--
--   nvim --headless --clean -l tests/run.lua [pattern]
--
-- Runs every tests/*_spec.lua (or only the tests whose "file: name" contains pattern) against a clean
-- Neovim with snacks.nvim's defaults. A test taking longer than $TEST_LIMIT_MS (default 5000) fails and
-- stops the run (exit code 137), which is the only way out of a test that hangs. snacks.nvim is found at $SNACKS_PATH, or where lazy.nvim installs it.
-- Claude Code itself is never run: tests use `cat` for the terminal and tests/fixtures/fake-claude for edits.

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local snacks_path = os.getenv("SNACKS_PATH") or (vim.fn.stdpath("data") .. "/lazy/snacks.nvim")
if vim.fn.isdirectory(snacks_path) == 0 then
  io.stderr:write("snacks.nvim not found at " .. snacks_path .. " (set SNACKS_PATH)\n")
  os.exit(1)
end
vim.opt.rtp:prepend(snacks_path)
vim.opt.rtp:prepend(root)
vim.o.columns, vim.o.lines = 100, 40
vim.o.swapfile = false
vim.o.showmode = false -- headless Neovim would print "-- INSERT --" among the results
local limit = tonumber(os.getenv("TEST_LIMIT_MS")) or 5000
-- auto_close off: tests stop terminals between cases, which snacks would report as errors
require("snacks").setup({ input = { enabled = true }, terminal = { auto_close = false } })

-- helpers for the specs
local T = {}
_G.T = T
T.root = root
T.fake_claude = root .. "/tests/fixtures/fake-claude"
T.tmp = vim.fn.tempname()
vim.fn.mkdir(T.tmp, "p")

function T.eq(actual, expected, what)
  if not vim.deep_equal(actual, expected) then
    error(("%s: expected %s, got %s"):format(what or "value", vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

function T.ok(cond, what)
  if not cond then
    error((what or "condition") .. " was false", 2)
  end
end

--- wait up to ms for fn() to be true
function T.wait(fn, ms, what)
  if not vim.wait(ms or 3000, fn, 20) then
    error("timed out waiting for " .. (what or "condition"), 2)
  end
end

function T.keys(keys)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

--- a file of n lines ("line 1", "line 2", ...) in a fresh folder, opened in the current window
function T.open_file(n)
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  -- resolved: on macOS the temp folder is a symlink (/var -> /private/var) and buffer names resolve it
  local path = vim.fn.resolve(dir) .. "/file.txt"
  local lines = {}
  for i = 1, n or 40 do
    lines[i] = "line " .. i
  end
  vim.fn.writefile(lines, path)
  vim.cmd.edit(vim.fn.fnameescape(path))
  return path
end

--- the non-floating windows
function T.windows()
  return vim.tbl_filter(function(w)
    return vim.api.nvim_win_get_config(w).relative == ""
  end, vim.api.nvim_list_wins())
end

--- the open snacks input window, if any
function T.input_win()
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "snacks_input" then
      return w
    end
  end
end

--- type text into the open input and submit it. the text is put in the input's buffer directly: the
--- input enters insert mode only once Neovim is idle, so typed keys could arrive in normal mode
function T.submit(text)
  local win = T.input_win()
  T.ok(win, "input open")
  vim.api.nvim_buf_set_lines(vim.api.nvim_win_get_buf(win), 0, -1, false, { text })
  vim.api.nvim_set_current_win(win)
  T.keys("<CR>")
end

--- the top-left screen cell of a floating window's border (0-based); nvim_win_get_position gives this,
--- so its text starts one row and one column further in
function T.border_pos(win)
  return vim.api.nvim_win_get_position(win)
end

--- 0-based screen row of a buffer line in a window
function T.screen_row(win, lnum)
  return vim.fn.screenpos(win, lnum, 1).row - 1
end

-- back to a single empty window, no terminals, plugin defaults
local function reset()
  if vim.fn.mode() ~= "n" then
    vim.cmd("stopinsert")
  end
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(w).relative ~= "" then
      pcall(vim.api.nvim_win_close, w, true)
    end
  end
  pcall(vim.cmd, "silent! only!")
  vim.cmd("enew!")
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if b ~= vim.api.nvim_get_current_buf() then
      pcall(vim.api.nvim_buf_delete, b, { force = true })
    end
  end
  vim.w.claude_return = nil
  vim.wait(50) -- let callbacks snacks scheduled for the deleted terminals run now, not mid-test
  require("claude").setup({ terminal = { cmd = "cat", continue = false } })
  -- the test programs start at once and don't take enter as part of a paste: no need to wait as for Claude
  require("claude.terminal").timing = { idle = 100, enter = 20 }
end

-- the watchdog: a thread that kills this process when a test runs past the limit. a thread rather
-- than a timer, because a test can block Neovim's event loop (and so any timer) outright. the current
-- test and its deadline go to a file the thread reads
local watch_file = T.tmp .. "/watchdog"
local passed, failed = 0, {}
local function watch(label)
  local fd = assert(io.open(watch_file, "w"))
  if label then
    fd:write(("%d\t%s\t%d passed, %d failed"):format(vim.uv.hrtime() + limit * 1e6, label, passed, #failed + 1))
  end
  fd:close()
end
watch(nil)
vim.uv.new_thread(function(pid, path, limit_ms)
  local uv = vim and vim.uv or require("luv")
  while true do
    uv.sleep(100)
    local fd = io.open(path, "r")
    if not fd then
      return
    end
    local deadline, label, counts = (fd:read("*a") or ""):match("^(%d+)\t(.-)\t(.*)$")
    fd:close()
    if deadline and uv.hrtime() > tonumber(deadline) then
      io.stdout:write(("  FAIL  %s\n        took longer than %d ms: stopping\n\n%s\n"):format(label, limit_ms, counts))
      io.stdout:flush()
      uv.kill(pid, "sigkill")
      return
    end
  end
end, vim.uv.os_getpid(), watch_file, limit)

local pattern = _G.arg and _G.arg[1]
local specs = vim.fn.glob(root .. "/tests/*_spec.lua", false, true)
table.sort(specs)
for _, file in ipairs(specs) do
  local name = vim.fn.fnamemodify(file, ":t:r")
  for _, case in ipairs(dofile(file)) do
    local label = name .. ": " .. case[1]
    if not pattern or label:find(pattern, 1, true) then
      watch(label)
      reset()
      local started = vim.uv.hrtime()
      local ok, err = xpcall(case[2], debug.traceback)
      watch(nil)
      local ms = math.floor((vim.uv.hrtime() - started) / 1e6)
      if ok then
        passed = passed + 1
        io.stdout:write(("  ok    %s (%d ms)\n"):format(label, ms))
      else
        failed[#failed + 1] = label
        io.stdout:write("  FAIL  " .. label .. "\n" .. err:gsub("\n", "\n        ") .. "\n")
      end
    end
  end
end
reset()
io.stdout:write(("\n%d passed, %d failed\n"):format(passed, #failed))
os.exit(#failed > 0 and 1 or 0)
