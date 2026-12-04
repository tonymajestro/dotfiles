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

-- where Claude Code keeps conversation transcripts: <dir><cwd, non-alphanumerics as "-">/<sessionId>.jsonl
M.projects_dir = vim.fn.expand("~/.claude/projects/")

local function transcript(session)
  if not (session.cwd and session.sessionId) then
    return nil
  end
  return M.projects_dir .. session.cwd:gsub("[^%w]", "-") .. "/" .. session.sessionId .. ".jsonl"
end

-- the end of a file, as lines (the first may be partial: only whole JSON lines decode)
local function tail(path, bytes)
  local fd = io.open(path, "r")
  if not fd then
    return nil
  end
  local size = fd:seek("end")
  fd:seek("set", math.max(size - bytes, 0))
  local data = fd:read("*a")
  fd:close()
  return vim.split(data, "\n", { plain = true })
end

local function text_of(content)
  if type(content) == "string" then
    return content
  end
  local parts = {}
  for _, c in ipairs(type(content) == "table" and content or {}) do
    if type(c) == "table" and c.type == "text" and type(c.text) == "string" then
      parts[#parts + 1] = c.text
    end
  end
  return #parts > 0 and table.concat(parts, "\n") or nil
end

--- Claude's latest reply to the user message containing tag, in the session's transcript
---@param session table from get()
---@param tag string
---@return string? reply nil when the message or a text reply to it isn't there (yet)
function M.reply(session, tag)
  local path = transcript(session)
  local lines = path and tail(path, 512 * 1024)
  if not lines then
    return nil
  end
  local reply, found
  for _, line in ipairs(lines) do
    local ok, entry = pcall(vim.json.decode, line)
    if ok and type(entry) == "table" and not entry.isSidechain and type(entry.message) == "table" then
      local text = text_of(entry.message.content)
      if entry.type == "user" and text and text:find(tag, 1, true) then
        found, reply = true, nil
      elseif found and entry.type == "assistant" and text then
        reply = text
      end
    end
  end
  return reply
end

return M
