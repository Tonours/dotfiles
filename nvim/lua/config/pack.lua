local M = {}

local plugin_files = {
  "plugins.completion",
  "plugins.editor",
  "plugins.ember",
  "plugins.lsp",
  "plugins.markdown",
  "plugins.search",
  "plugins.telescope",
  "plugins.theme",
  "plugins.treesitter",
  "plugins.ui",
  "plugins.which-key",
}

local main_modules = {
  ["bufferline.nvim"] = "bufferline",
  ["catppuccin.nvim"] = "catppuccin",
  ["conform.nvim"] = "conform",
  ["gitsigns.nvim"] = "gitsigns",
  ["grug-far.nvim"] = "grug-far",
  ["mini.bufremove"] = "mini.bufremove",
  ["neo-tree.nvim"] = "neo-tree",
  ["nvim-cmp"] = "cmp",
  ["render-markdown.nvim"] = "render-markdown",
  ["telescope.nvim"] = "telescope",
  ["which-key.nvim"] = "which-key",
}

local registry = {}
local order = {}
local later_queue = {}

local function plugin_name(short)
  return short:match("([^/]+)$")
end

local function as_list(value)
  return type(value) == "string" and { value } or value
end

local function normalize(entry)
  if type(entry) == "string" then
    entry = { entry }
  end

  local name = entry.name or plugin_name(entry[1])
  local spec = registry[name]
  if not spec then
    spec = { deps = {}, loaded = false, name = name, src = "https://github.com/" .. entry[1] }
    registry[name] = spec
    table.insert(order, spec)
  end

  local fields = {
    build = entry.build,
    cmd = as_list(entry.cmd),
    config = entry.config,
    event = as_list(entry.event),
    ft = as_list(entry.ft),
    init = entry.init,
    keys = entry.keys,
    lazy = entry.lazy,
    opts = entry.opts,
    priority = entry.priority,
    version = entry.branch or entry.version,
  }
  for key, value in pairs(fields) do
    if spec[key] == nil then
      spec[key] = value
    end
  end

  for _, dep in ipairs(entry.dependencies or {}) do
    local dep_name = normalize(dep).name
    if not vim.tbl_contains(spec.deps, dep_name) then
      table.insert(spec.deps, dep_name)
    end
  end

  return spec
end

local function run_make(spec, dir)
  local ok, result = pcall(function()
    return vim.system({ "make" }, { cwd = dir }):wait()
  end)
  if not ok or result.code ~= 0 then
    local detail = ok and (result.stderr or "") or tostring(result)
    vim.notify(spec.name .. " build failed: " .. detail, vim.log.levels.WARN)
  end
end

local function rebuild_missing_artifact(spec, dir)
  if spec.build == "make" and not vim.uv.fs_stat(vim.fs.joinpath(dir, "build", "libfzf.so")) then
    run_make(spec, dir)
  end
end

local load_depth = 0

local function source_after_plugin_scripts(spec)
  for _, dep in ipairs(spec.deps) do
    source_after_plugin_scripts(registry[dep])
  end
  if not spec.after_dir then
    return
  end

  local dir = spec.after_dir
  spec.after_dir = nil
  for _, path in ipairs(vim.fn.glob(dir .. "/after/plugin/**/*.{vim,lua}", false, true)) do
    local ok, err = pcall(vim.cmd.source, { path, magic = { file = false } })
    if not ok then
      vim.notify(path .. ": " .. tostring(err), vim.log.levels.WARN)
    end
  end
end

local function on_pack_changed(event)
  local spec = registry[event.data.spec.name]
  local kind = event.data.kind
  if not spec or type(spec.build) ~= "string" or (kind ~= "install" and kind ~= "update") then
    return
  end

  if spec.build == "make" then
    run_make(spec, event.data.path)
  elseif kind == "update" and spec.build:sub(1, 1) == ":" and M.load(spec.name) then
    vim.cmd(spec.build:sub(2))
  end
end

local function setup_plugin(spec)
  local opts = spec.opts
  if type(opts) == "function" then
    opts = opts(spec, {})
  end

  if type(spec.config) == "function" then
    spec.config(spec, opts)
  elseif opts then
    local module = main_modules[spec.name]
    if module then
      require(module).setup(opts)
    end
  end
end

local function load_spec(spec)
  for _, dep in ipairs(spec.deps) do
    M.load(dep)
  end

  if not spec.added then
    if not pcall(vim.cmd.packadd, spec.name) then
      return false, "is not installed. Restart Neovim to install plugins."
    end
    spec.added = true
    local dir = vim.fn.globpath(vim.o.packpath, "pack/*/opt/" .. spec.name, false, true)[1]
    if vim.v.vim_did_init == 1 then
      spec.after_dir = dir
    end
    rebuild_missing_artifact(spec, dir)
  end

  local ok, err = xpcall(setup_plugin, debug.traceback, spec)
  if not ok then
    return false, "setup failed: " .. tostring(err)
  end

  return true
end

function M.load(name)
  local spec = registry[name]
  if not spec then
    return false
  end
  if spec.loaded or spec.loading then
    return true
  end

  spec.loading = true
  load_depth = load_depth + 1
  local ok, reason = load_spec(spec)
  load_depth = load_depth - 1
  spec.loading = false
  if not ok then
    vim.notify(spec.name .. " " .. reason, vim.log.levels.WARN)
    return false
  end

  spec.loaded = true
  if load_depth == 0 then
    source_after_plugin_scripts(spec)
  end
  return true
end

function M.require(plugin, module)
  if not M.load(plugin_name(plugin)) then
    return nil
  end

  local ok, loaded = pcall(require, module)
  if not ok then
    vim.notify(module .. " not available", vim.log.levels.ERROR)
    return nil
  end

  return loaded
end

local function on_cmd(spec)
  for _, cmd in ipairs(spec.cmd or {}) do
    vim.api.nvim_create_user_command(cmd, function(cmd_opts)
      for _, stub in ipairs(spec.cmd) do
        pcall(vim.api.nvim_del_user_command, stub)
      end
      if not M.load(spec.name) then
        if not spec.added then
          on_cmd(spec)
        end
        return
      end
      vim.cmd(string.format("%s%s %s", cmd, cmd_opts.bang and "!" or "", cmd_opts.args))
    end, { bang = true, complete = "file", nargs = "*" })
  end
end

local function on_event(spec)
  local events = {}
  local wants_later = false
  for _, event in ipairs(spec.event or {}) do
    if event == "VeryLazy" then
      wants_later = true
    else
      table.insert(events, event)
    end
  end

  if wants_later then
    table.insert(later_queue, spec.name)
  end

  if #events > 0 then
    vim.api.nvim_create_autocmd(events, {
      group = vim.api.nvim_create_augroup("etabli_pack_" .. spec.name, { clear = true }),
      once = true,
      callback = function()
        M.load(spec.name)
      end,
    })
  end
end

local function on_ft(spec)
  if not spec.ft then
    return
  end

  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("etabli_pack_ft_" .. spec.name, { clear = true }),
    pattern = spec.ft,
    once = true,
    callback = function()
      M.load(spec.name)
    end,
  })
end

local function on_keys(spec)
  for _, key in ipairs(spec.keys or {}) do
    vim.keymap.set(key.mode or "n", key[1], function()
      if M.load(spec.name) and type(key[2]) == "function" then
        key[2]()
      end
    end, { desc = key.desc, silent = true })
  end
end

local function fire_later()
  vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy", modeline = false })
end

function M.setup()
  for _, file in ipairs(plugin_files) do
    for _, entry in ipairs(require(file)) do
      normalize(entry)
    end
  end

  vim.api.nvim_create_autocmd("PackChanged", {
    group = vim.api.nvim_create_augroup("etabli_pack_build", { clear = true }),
    callback = on_pack_changed,
  })

  local pack_specs = vim.tbl_map(function(spec)
    return { src = spec.src, version = spec.version, name = spec.name }
  end, order)
  local ok, err = pcall(vim.pack.add, pack_specs, { load = function() end })
  if not ok then
    vim.schedule(function()
      vim.notify(tostring(err), vim.log.levels.ERROR)
    end)
  end

  for _, spec in ipairs(order) do
    if type(spec.init) == "function" then
      spec.init(spec)
    end
    on_cmd(spec)
    on_event(spec)
    on_ft(spec)
    on_keys(spec)
  end

  for _, spec in ipairs(order) do
    if spec.lazy == false then
      M.load(spec.name)
    end
  end

  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("etabli_pack_later", { clear = true }),
    pattern = "VeryLazy",
    once = true,
    callback = function()
      for _, name in ipairs(later_queue) do
        M.load(name)
      end
    end,
  })

  vim.api.nvim_create_autocmd("UIEnter", {
    group = vim.api.nvim_create_augroup("etabli_pack_verylazy", { clear = true }),
    once = true,
    callback = function()
      vim.defer_fn(fire_later, 40)
    end,
  })
end

return M
