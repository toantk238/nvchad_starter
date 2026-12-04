require("nvchad.configs.lspconfig").defaults()

-- Templates with {% %} / {{ }} are detected as htmldjango; attach html LSP there too
vim.lsp.config("html", { filetypes = { "html", "htmldjango" } })

local servers = { "html", "cssls" }
vim.lsp.enable(servers)

-- read :h vim.lsp.config for changing options of lsp servers 
