local M = {}

function M.setup()
  local lspconfig = require("lspconfig")
  local capabilities = require("cmp_nvim_lsp").default_capabilities()


  -- LSP keymaps
  local on_attach = function(client, bufnr)
    local opts = { noremap = true, silent = true, buffer = bufnr }
    vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)
    vim.keymap.set("n", "gr", vim.lsp.buf.references, opts)
    vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)
    vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, opts)
    vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, opts)
    vim.keymap.set("n", "<leader>d", vim.diagnostic.open_float, opts)
    vim.keymap.set("n", "<leader>p", vim.diagnostic.goto_prev, opts)
    vim.keymap.set("n", "<leader>n", vim.diagnostic.goto_next, opts)
  end

  -- Setup language servers
  lspconfig.lua_ls.setup({
    on_attach = on_attach,
    capabilities = capabilities,
  })

  lspconfig.bashls.setup({
    on_attach = on_attach,
    capabilities = capabilities,
  })

  -- lspconfig.ts_ls.setup({
  --   on_attach = on_attach,
  --   capabilities = capabilities,
  -- })

  -- lspconfig.ts_ls.setup({
  -- on_attach = on_attach,
  -- capabilities = capabilities,
  -- filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },

  lspconfig.ts_ls.setup({
    on_attach = on_attach,
    capabilities = capabilities,
    settings = {
      typescript = {
        inlayHints = {
          includeInlayParameterNameHints = "all",
          includeInlayParameterNameHintsWhenArgumentMatchesName = false,
          includeInlayFunctionParameterTypeHints = true,
          includeInlayVariableTypeHints = true,
          includeInlayPropertyDeclarationTypeHints = true,
          includeInlayFunctionLikeReturnTypeHints = true,
          includeInlayEnumMemberValueHints = true
        },
        preferences = {
          importModuleSpecifierPreference = "non-relative", -- "@/*" style
          includeCompletionsForModuleExports = true,
          includeCompletionsWithInsertText = true
        }
      },
      javascript = {
        inlayHints = {
          includeInlayParameterNameHints = "all",
          includeInlayParameterNameHintsWhenArgumentMatchesName = false,
          includeInlayFunctionParameterTypeHints = true,
          includeInlayVariableTypeHints = true,
          includeInlayPropertyDeclarationTypeHints = true,
          includeInlayFunctionLikeReturnTypeHints = true,
          includeInlayEnumMemberValueHints = true
        },
        preferences = {
          importModuleSpecifierPreference = "non-relative",
          includeCompletionsForModuleExports = true,
          includeCompletionsWithInsertText = true
        }
      }
    }
  })

  lspconfig.html.setup({
    on_attach = on_attach,
    capabilities = capabilities,
  })

  lspconfig.cssls.setup({
    on_attach = on_attach,
    capabilities = capabilities,
  })

  lspconfig.emmet_ls.setup({
    on_attach = on_attach,
    capabilities = capabilities,
    filetypes = { "html", "css", "javascript", "javascriptreact", "typescript", "typescriptreact" },
  })

  lspconfig.gopls.setup({
  on_attach = on_attach,
  capabilities = capabilities,
})



  -- Enable LSP status in statusline
  vim.diagnostic.config({
    virtual_text = true,
    signs = true,
    underline = true,
    update_in_insert = true,
    severity_sort = true,
  })
end

return M 
