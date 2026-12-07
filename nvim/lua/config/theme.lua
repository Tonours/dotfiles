local M = {}

function M.setup()
  if not require("config.pack").load("catppuccin.nvim") then
    local p = require("config.palette")
    vim.o.background = "dark"
    vim.api.nvim_set_hl(0, "Normal", { fg = p.text, bg = p.base })
    vim.api.nvim_set_hl(0, "NormalFloat", { fg = p.text, bg = p.mantle })
    vim.api.nvim_set_hl(0, "FloatBorder", { fg = p.surface0, bg = p.mantle })
    vim.api.nvim_set_hl(0, "StatusLine", { fg = p.text, bg = p.mantle })
    vim.g.colors_name = "etabli-mocha-fallback"
  end
end

return M
