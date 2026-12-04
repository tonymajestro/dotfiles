-- Claude Code writes each running session to ~/.claude/sessions/<pid>.json, with its "name" (what
-- /rename sets) and "status"
local M = {}

-- where Claude Code keeps them (a field so tests can point it elsewhere)
M.dir = vim.fn.expand("~/.claude/sessions/")

local function read(pid)
  local fd = pid and io.open(M.dir .. pid .. ".json", "r")
  if not fd then
    return nil
  end
  local ok, data = pcall(vim.json.decode, fd:read("*a"))
  fd:close()
  return ok and type(data) == "table" and data or nil
end

--- the session of the Claude Code process running in a terminal buffer, or nil when unknown.
--- the terminal's job may be a shell ("claude ... || claude ..."), so claude can be its child
---@param buf? integer terminal buffer, default the current one
---@return table?
function M.get(buf)
  local b = vim.b[buf or 0]
  local session = read(b.claude_pid)
  if session then
    return session
  end
  -- look the process up again, at most every 2 seconds (claude may still be starting, or was restarted)
  local now = vim.uv.now()
  if b.claude_pid_checked and now - b.claude_pid_checked < 2000 then
    return nil
  end
  b.claude_pid_checked = now
  local job = b.terminal_job_pid
  if not job then
    return nil
  end
  local pids = { job }
  for _, line in ipairs(vim.fn.systemlist({ "ps", "-A", "-o", "pid=,ppid=" })) do
    local pid, ppid = line:match("(%d+)%s+(%d+)")
    if tonumber(ppid) == job then
      pids[#pids + 1] = tonumber(pid)
    end
  end
  for _, pid in ipairs(pids) do
    session = read(pid)
    if session then
      b.claude_pid = pid
      return session
    end
  end
end

return M
