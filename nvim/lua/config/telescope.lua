local M = {}

local excluded_dirs = { ".git", "node_modules", "dist", "coverage", ".cache", "build", "out" }

function M.find_command()
  local command = { "fd", "--type", "f", "--strip-cwd-prefix" }
  for _, dir in ipairs(excluded_dirs) do
    vim.list_extend(command, { "--exclude", dir })
  end
  return command
end

function M.grep_globs()
  local globs = {}
  for _, dir in ipairs(excluded_dirs) do
    vim.list_extend(globs, { "-g", "!" .. dir })
  end
  return globs
end

function M.require(module)
  return require("config.pack").require("nvim-telescope/telescope.nvim", module)
end

return M
