-- edit.mode = "session": requests go to the terminal's session (tests/fixtures/fake-claude-session)
local claude = require("claude")
local session = require("claude.session")

local ns_lines = vim.api.nvim_create_namespace("claude_edit_lines")
local fake = T.root .. "/tests/fixtures/fake-claude-session"

-- run fn with the fake session's status and transcript folders, and errors collected
local function with_session(fn)
  local base = vim.fn.tempname()
  local sessions, projects = base .. "/sessions/", base .. "/projects/"
  vim.fn.mkdir(sessions, "p")
  vim.fn.mkdir(projects, "p")
  vim.env.FAKE_CLAUDE_SESSIONS, vim.env.FAKE_CLAUDE_PROJECTS = sessions, projects
  local old_dir, old_projects, notify = session.dir, session.projects_dir, vim.notify
  session.dir, session.projects_dir = sessions, projects
  local messages = {}
  vim.notify = function(msg, level)
    messages[#messages + 1] = { msg = msg, level = level }
  end
  claude.setup({
    terminal = { cmd = fake, continue = false, position = "bottom" },
    edit = { mode = "session", timeout = 10 },
  })
  local ok, err = pcall(fn, messages)
  session.dir, session.projects_dir, vim.notify = old_dir, old_projects, notify
  if not ok then
    error(err, 0)
  end
end

local function ask(request)
  claude.edit()
  T.wait(function()
    return T.input_win() ~= nil
  end, 2000, "the input")
  T.submit(request)
end

local function edited(buf)
  return vim.api.nvim_buf_get_lines(buf, -2, -1, false)[1] == "-- edited by fake session"
end

return {
  { "starts the session hidden, sends the request and reloads the change", function()
    with_session(function(messages)
      local path = T.open_file(10)
      local buf = vim.api.nvim_get_current_buf()
      vim.api.nvim_win_set_cursor(0, { 3, 0 })
      ask("change it")
      -- snacks confirms the input on the next tick: wait for the session to start
      T.wait(function()
        return require("claude.terminal").get() ~= nil
      end, 2000, "the session to start")
      T.eq(#T.windows(), 1, "terminal hidden again")
      T.eq(vim.api.nvim_buf_get_name(0), path, "still on the file")
      T.wait(function()
        return edited(buf)
      end, 4000, "the edit to reload")
      T.eq(#messages, 0, "messages")
      T.eq(#vim.api.nvim_buf_get_extmarks(buf, ns_lines, 0, -1, {}), 0, "highlight cleared")
      local term = require("claude.terminal").get()
      local sent = table.concat(vim.api.nvim_buf_get_lines(term.buf, 0, -1, false), "")
      T.ok(sent:find("lines 3: change it", 1, true), "request typed into the session")
      T.ok(sent:find('model "haiku"', 1, true), "model in the request")
    end)
  end },

  { "uses a session that's already running", function()
    with_session(function(messages)
      T.open_file(10)
      local buf = vim.api.nvim_get_current_buf()
      claude.toggle()
      local term = require("claude.terminal").get()
      claude.toggle()
      T.wait(function()
        return session.get(term.buf) ~= nil
      end, 5000, "the session")
      ask("change it")
      T.wait(function()
        return edited(buf)
      end, 4000, "the edit")
      T.eq(#Snacks.terminal.list(), 1, "one terminal")
      T.eq(#messages, 0, "messages")
    end)
  end },

  { "a NVIM_EDIT_FAILED reply is shown as an error", function()
    with_session(function(messages)
      T.open_file(10)
      ask("please-fail")
      T.wait(function()
        return #messages > 0
      end, 4000, "the error")
      T.eq(messages[1].level, vim.log.levels.ERROR, "level")
      T.eq(messages[1].msg, "Claude failed: fake reason", "message")
    end)
  end },

  { "fails when Claude stops to ask for input", function()
    with_session(function(messages)
      local path = T.open_file(10)
      ask("please-ask")
      T.wait(function()
        return #messages > 0
      end, 4000, "the error")
      T.eq(messages[1].level, vim.log.levels.ERROR, "level")
      T.ok(messages[1].msg:find("stopped to ask", 1, true), "message: " .. messages[1].msg)
      T.eq(#vim.fn.readfile(path), 10, "file unchanged")
      local term = require("claude.terminal").get()
      T.wait(function()
        return (session.get(term.buf) or {}).dismissed == true
      end, 2000, "the prompt to be dismissed with <Esc>")
    end)
  end },
}
