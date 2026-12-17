-- Clipboard provider through lemonade, mirroring the `lemonade()` wrapper in
-- dotfiles/.functions.sh: inside an SSH session whose `sshc` tunnel is open
-- (remote 2490 -> local 1234, see dotfiles/.ssh.sh), talk to port 2490 so the
-- clipboard reaches the machine we came from rather than a lemonade server this
-- remote may run on 1234. Otherwise use lemonade's configured port.
--
-- The decision is made per call (cached briefly), not at startup: the tunnel can
-- come and go, and tmux refreshes SSH_CONNECTION on every attach.
local M = {}

local TUNNEL_PORT = 2490
local CACHE_MS = 5000

local function succeeds(cmd)
  local ok, res = pcall(function()
    return vim.system(cmd, { text = true }):wait(1000)
  end)
  return ok and res.code == 0, ok and res.stdout or ""
end

-- Are we in an SSH session? A tmux pane keeps the environment it started with,
-- so inside tmux ask tmux for the session's current SSH_CONNECTION.
local function in_ssh()
  if vim.env.TMUX and vim.env.TMUX ~= "" then
    local ok, out = succeeds { "tmux", "show-environment", "SSH_CONNECTION" }
    return ok and out:match "^SSH_CONNECTION=" ~= nil
  end
  return vim.env.SSH_CONNECTION ~= nil and vim.env.SSH_CONNECTION ~= ""
end

-- Check the listening sockets; never connect to test the port: a connection that
-- closes without sending a request wedges the lemonade server for good.
local function tunnel_up()
  if vim.uv.os_uname().sysname == "Darwin" then
    return (succeeds { "lsof", "-nP", "-iTCP:" .. TUNNEL_PORT, "-sTCP:LISTEN" })
  end
  local ok, out = succeeds { "ss", "-Hltn", "sport = :" .. TUNNEL_PORT }
  return ok and out:match "%S" ~= nil
end

local cached_args, cached_at = nil, 0

local function base_args()
  local now = vim.uv.now()
  if not cached_args or now - cached_at > CACHE_MS then
    cached_args = { "lemonade" }
    if in_ssh() and tunnel_up() then
      table.insert(cached_args, "--port=" .. TUNNEL_PORT)
    end
    cached_at = now
  end
  return vim.deepcopy(cached_args)
end

local function cmd(action)
  local args = base_args()
  vim.list_extend(args, { action, "--host=127.0.0.1" })
  return args
end

-- For a linewise yank Neovim already ends `lines` with "", so the join ends in
-- exactly one "\n" (as the builtin command provider sends). Adding another one
-- doubled it: an extra blank line on every paste of `yy` text.
local function copy(lines, _)
  vim.system(cmd "copy", { stdin = table.concat(lines, "\n") })
end

local function paste()
  local res = vim.system(cmd "paste", { text = true }):wait()
  if res.code ~= 0 then
    return {}
  end
  -- Same shape as systemlist(cmd, '', 1): a trailing newline makes it linewise.
  return vim.split(res.stdout or "", "\n", { plain = true })
end

function M.clipboard()
  return {
    name = "lemonade",
    copy = { ["+"] = copy, ["*"] = copy },
    paste = { ["+"] = paste, ["*"] = paste },
    cache_enabled = false,
  }
end

return M
