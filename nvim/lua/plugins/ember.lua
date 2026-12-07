local function enable_handlebars_syntax(bufnr)
  vim.treesitter.stop(bufnr)

  vim.api.nvim_buf_call(bufnr, function()
    vim.b.current_syntax = nil
    vim.bo.syntax = "handlebars"
    vim.cmd("runtime! syntax/handlebars.vim")
  end)
end

return {
  {
    "joukevandermaas/vim-ember-hbs",
    ft = { "handlebars", "html.handlebars" },
    config = function()
      local filetypes = { "handlebars", "html.handlebars" }
      vim.api.nvim_create_autocmd("FileType", {
        pattern = filetypes,
        callback = function(args)
          enable_handlebars_syntax(args.buf)
        end,
      })

      for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(bufnr) and vim.tbl_contains(filetypes, vim.bo[bufnr].filetype) then
          enable_handlebars_syntax(bufnr)
        end
      end
    end,
  },
}
