local function setup_servers()
  local lsp = require("config.lsp")
  local capabilities = lsp.capabilities()
  local servers = lsp.servers()

  vim.lsp.config("*", {
    capabilities = capabilities,
  })

  for name, server_opts in pairs(servers) do
    if not lsp.server_is_available(name) then
      goto continue
    end

    vim.lsp.config(name, server_opts)
    vim.lsp.enable(name)

    ::continue::
  end

  if lsp.server_is_available("glint") then
    vim.lsp.config("glint", {
      root_dir = lsp.glint_root_dir,
    })
    vim.lsp.enable("glint")
  end

  if lsp.server_is_available("intelephense") then
    vim.lsp.config("intelephense", {
      cmd = { "intelephense", "--stdio" },
    })
    vim.lsp.enable("intelephense")
  end

  lsp.setup_keymaps()
end

return {
  {
    "neovim/nvim-lspconfig",
    version = "d224a1920728",
    event = { "BufReadPost", "BufNewFile" },
    dependencies = {
      "hrsh7th/cmp-nvim-lsp",
    },
    config = setup_servers,
  },
  {
    "stevearc/conform.nvim",
    version = "619363c30309",
    lazy = false,
    opts = function()
      local lsp = require("config.lsp")
      local formatters_by_ft = {}
      for filetype in pairs(lsp.prettier_filetypes) do
        formatters_by_ft[filetype] = lsp.prettier_formatters
      end

      return {
        formatters_by_ft = formatters_by_ft,
        notify_on_error = true,
        format_on_save = function(bufnr)
          if vim.b[bufnr].large_file then
            return nil
          end
          return { timeout_ms = 1500, lsp_format = "fallback" }
        end,
      }
    end,
  },
}
