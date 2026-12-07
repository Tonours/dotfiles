return {
  {
    "echasnovski/mini.bufremove",
    keys = {
      { "<leader>bd", function() require("mini.bufremove").delete(0, false) end, desc = "Delete buffer" },
      { "<leader>bD", function() require("mini.bufremove").delete(0, true) end, desc = "Delete buffer (force)" },
    },
    opts = {},
  },
  {
    "lewis6991/gitsigns.nvim",
    version = "eb60cc7b94c4",
    event = "VeryLazy",
    opts = {
      current_line_blame = true,
      current_line_blame_opts = {
        delay = 1000,
        ignore_whitespace = true,
      },
      signcolumn = true,
      numhl = false,
      linehl = false,
      word_diff = false,
      -- Performance optimizations
      max_file_length = 4000, -- Reduced from 6000
      update_debounce = 1500, -- Increased from 1000ms
      attach_to_untracked = false,
      preview_config = {
        border = "single",
        style = "minimal",
        relative = "cursor",
        row = 0,
        col = 1,
      },
      watch_gitdir = {
        interval = 5000, -- Increased from 3000ms
        follow_files = true,
      },
      sign_priority = 6,
      -- Additional performance: reduce internal operations
      trouble = false, -- Disable trouble integration
    },
  },
}
