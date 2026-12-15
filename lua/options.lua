require "nvchad.options"

-- add yours here!

-- local o = vim.o
-- o.cursorlineopt ='both' -- to enable cursorline!
-- Verify if lemonade is installed

if vim.fn.executable "lemonade" == 1 then
  vim.g.clipboard = require("custom.lemonade").clipboard()
end

if vim.fn.executable "win32yank.exe" == 1 then
  vim.g.clipboard = "win32yank"
end

vim.g.wordmotion_prefix = "<Leader>"
