-- Installed JDKs, for jdtls: jdtls itself runs on the newest one, and all of them are registered as
-- execution environments (JavaSE-17 -> JDK 17, ...) so each project is checked against the JDK
-- version it targets instead of the one jdtls runs on.
local M = {}

local function major_of(version)
  local legacy = version:match("^1%.(%d+)") -- 1.8.0_492 -> 8
  return tonumber(legacy or version:match("^(%d+)"))
end

-- { { version = "21.0.11", path = "/.../Home" }, ... }, in no particular order
local function find_jdks()
  local found = {}
  if vim.fn.has("mac") == 1 then
    -- lines look like: `    21.0.11 (arm64) "Amazon.com Inc." - "Amazon Corretto 21" /Library/Java/.../Home`
    local out = vim.system({ "/usr/libexec/java_home", "-V" }, { text = true }):wait()
    for line in ((out.stderr or "") .. (out.stdout or "")):gmatch("[^\n]+") do
      local version, path = line:match("^%s+(%S+) .- (/.+)$")
      if version and vim.uv.fs_stat(path .. "/bin/java") then
        table.insert(found, { version = version, path = path })
      end
    end
  else
    for _, path in ipairs(vim.fn.glob("/usr/lib/jvm/*", false, true)) do
      local release = io.open(path .. "/release")
      if release then
        local version = release:read("*a"):match('JAVA_VERSION="([^"]+)"')
        release:close()
        if version and vim.uv.fs_stat(path .. "/bin/java") then
          table.insert(found, { version = version, path = path })
        end
      end
    end
  end
  return found
end

local cache

-- returns { runtimes = { { name = "JavaSE-17", path = ... }, ... }, newest = { major = 25, path = ... } }
function M.get()
  if cache then
    return cache
  end
  local by_major = {}
  for _, jdk in ipairs(find_jdks()) do
    local major = major_of(jdk.version)
    -- keep the newest install of each major version
    if major and (not by_major[major] or vim.version.lt(by_major[major].version, jdk.version)) then
      by_major[major] = { version = jdk.version, path = jdk.path, major = major }
    end
  end

  cache = { runtimes = {} }
  for major, jdk in vim.spairs(by_major) do
    local name = major <= 8 and ("JavaSE-1." .. major) or ("JavaSE-" .. major)
    table.insert(cache.runtimes, { name = name, path = jdk.path })
    cache.newest = jdk -- spairs iterates in ascending order, so the last one is the newest
  end
  return cache
end

return M
