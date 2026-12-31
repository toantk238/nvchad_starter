-- Types for `from kitty...` / `from kittens...` when editing kitty's config dir.
-- The installed kitty isn't enough: fast_data_types is a compiled module whose
-- .pyi is only in the source tree, and the macOS app has no .py files at all.
-- So fetch the source of the installed version into the cache and add it to that
-- pyright client's extraPaths. A kitty upgrade is picked up the next time
-- pyright starts, or right away with :KittyTypesUpdate (which always downloads).
local M = {}

local cache = vim.fs.joinpath(vim.fn.stdpath "cache", "kitty-src")

local function is_kitty_config(root)
  return root and (vim.uv.fs_stat(root .. "/kitty.conf") or vim.uv.fs_stat(root .. "/.config/kitty/kitty.conf")) ~= nil
end

local function kitty_exe()
  for _, exe in ipairs { "kitty", "/Applications/kitty.app/Contents/MacOS/kitty" } do
    if vim.fn.executable(exe) == 1 then
      return exe
    end
  end
end

local function add_path(client, dir)
  client.settings = vim.tbl_deep_extend("force", client.settings or {}, {
    python = { analysis = { extraPaths = { dir } } },
  })
  client:notify("workspace/didChangeConfiguration", { settings = client.settings })
end

local function download(version, dir, on_done)
  local tmp = dir .. ".tmp" .. vim.uv.os_getpid()
  vim.fn.mkdir(tmp, "p")
  local tarball = tmp .. "/src.tar.gz"
  local top = "kitty-" .. version
  local function finish(err)
    if not err then
      -- Give the compiled module a source file, or pyright warns on its import.
      vim.fn.writefile({}, tmp .. "/kitty/fast_data_types.py")
      vim.fs.rm(dir, { recursive = true, force = true })
      _, err = vim.uv.fs_rename(tmp, dir)
    end
    vim.fs.rm(tmp, { recursive = true, force = true })
    if err then
      vim.notify("kitty types: " .. err, vim.log.levels.WARN)
      return
    end
    -- Drop the source of older versions.
    for name, kind in vim.fs.dir(cache) do
      if kind == "directory" and name ~= version and not name:find ".tmp" then
        vim.fs.rm(vim.fs.joinpath(cache, name), { recursive = true, force = true })
      end
    end
    on_done()
  end
  local url = ("https://github.com/kovidgoyal/kitty/archive/refs/tags/v%s.tar.gz"):format(version)
  vim.system({ "curl", "-fsSL", "--max-time", "120", "-o", tarball, url }, {}, function(curl)
    if curl.code ~= 0 then
      return vim.schedule_wrap(finish)("download failed: " .. curl.stderr)
    end
    vim.system(
      { "tar", "-xzf", tarball, "-C", tmp, "--strip-components=1", top .. "/kitty", top .. "/kittens" },
      {},
      vim.schedule_wrap(function(tar)
        vim.fs.rm(tarball, { force = true })
        finish(tar.code ~= 0 and ("unpack failed: " .. tar.stderr) or nil)
      end)
    )
  end)
end

--- Call from pyright's on_init. Does nothing outside a kitty config.
--- `force` downloads again even when this version is cached.
function M.setup(client, force)
  local exe = is_kitty_config(client.root_dir) and kitty_exe()
  if not exe then
    return
  end
  vim.system(
    { exe, "--version" },
    { text = true },
    vim.schedule_wrap(function(res)
      local version = (res.stdout or ""):match "^kitty (%d+%.%d+%.%d+)"
      if not version then
        return
      end
      local dir = vim.fs.joinpath(cache, version)
      if not force and vim.uv.fs_stat(dir) then
        add_path(client, dir)
      else
        download(version, dir, function()
          add_path(client, dir)
          vim.notify("kitty types: ready for " .. version)
        end)
      end
    end)
  )
end

vim.api.nvim_create_user_command("KittyTypesUpdate", function()
  local client = vim.lsp.get_clients({ bufnr = 0, name = "pyright" })[1]
  if not client or not is_kitty_config(client.root_dir) then
    vim.notify("kitty types: open a Python file of the kitty config first", vim.log.levels.WARN)
    return
  end
  M.setup(client, true)
end, { desc = "Download the types of the installed kitty again" })

return M
