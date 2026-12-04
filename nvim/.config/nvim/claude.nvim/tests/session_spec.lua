local session = require("claude.session")

-- a terminal running cmd; returns its buffer
local function start(cmd)
  vim.cmd("terminal " .. cmd)
  T.wait(function()
    return vim.b.terminal_job_pid ~= nil
  end)
  return vim.api.nvim_get_current_buf()
end

local function write_session(dir, pid, data)
  vim.fn.writefile({ vim.json.encode(data) }, dir .. "/" .. pid .. ".json")
end

local function with_dir(fn)
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  local old = session.dir
  session.dir = dir .. "/"
  local ok, err = pcall(fn, dir)
  session.dir = old
  if not ok then
    error(err, 0)
  end
end

return {
  { "reads the session of the terminal's process", function()
    with_dir(function(dir)
      local buf = start("sleep 30")
      write_session(dir, vim.b[buf].terminal_job_pid, { name = "my-session", status = "idle" })
      local s = session.get(buf)
      T.ok(s, "session found")
      T.eq(s.name, "my-session", "name")
      T.eq(s.status, "idle", "status")
    end)
  end },

  { "finds the session of a child process (claude started by a shell)", function()
    with_dir(function(dir)
      local buf = start("sh -c 'sleep 30; true'")
      local job = vim.b[buf].terminal_job_pid
      local child
      T.wait(function()
        for _, line in ipairs(vim.fn.systemlist({ "ps", "-A", "-o", "pid=,ppid=" })) do
          local pid, ppid = line:match("(%d+)%s+(%d+)")
          if tonumber(ppid) == job then
            child = tonumber(pid)
          end
        end
        return child ~= nil
      end, 3000, "the child process")
      write_session(dir, child, { name = "child-session" })
      T.eq((session.get(buf) or {}).name, "child-session", "name")
    end)
  end },

  { "nil when there's no session", function()
    with_dir(function()
      local buf = start("sleep 30")
      T.eq(session.get(buf), nil, "session")
    end)
  end },

  { "nil for a buffer that isn't a terminal", function()
    with_dir(function()
      T.open_file()
      T.eq(session.get(0), nil, "session")
    end)
  end },
}
