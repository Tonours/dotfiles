#!/usr/bin/env nvim

local t = require("tests.helpers")

local root = vim.fn.tempname()
local opt_dir = vim.fs.joinpath(root, "pack", "core", "opt")
vim.opt.packpath:prepend(root)

local function install(name, plugin_lua)
  local dir = vim.fs.joinpath(opt_dir, name)
  vim.fn.mkdir(vim.fs.joinpath(dir, "plugin"), "p")
  if plugin_lua then
    vim.fn.writefile(vim.split(plugin_lua, "\n"), vim.fs.joinpath(dir, "plugin", name .. ".lua"))
  end
  return dir
end

local function record_load(name)
  return string.format("vim.g.load_order = (vim.g.load_order or '') .. '%s,'", name)
end

local presses, missing_presses, flaky_presses, needsdep_presses = 0, 0, 0, 0
local fixtures = {
  ["plugins.completion"] = {
    { "acme/solo", version = "v1.0.0", event = "InsertEnter" },
    { "acme/solo", version = "v9.9.9", event = "BufEnter" },
    { "acme/first", event = "VeryLazy" },
    { "acme/combo", keys = { { "zc", function() end } }, dependencies = { "acme/depa" } },
    { "acme/combo", dependencies = { "acme/depb" } },
  },
  ["plugins.editor"] = {
    { "acme/keyed", keys = { { "zq", function() presses = presses + 1 end, desc = "fake" } } },
    { "acme/missing", keys = { { "zm", function() missing_presses = missing_presses + 1 end } } },
    {
      "acme/flaky",
      keys = { { "zf", function() flaky_presses = flaky_presses + 1 end } },
      config = function()
        if vim.g.flaky_fail then
          error("flaky boom")
        end
      end,
    },
    {
      "acme/needsdep",
      keys = { { "zd", function() needsdep_presses = needsdep_presses + 1 end } },
      dependencies = { "acme/absentdep" },
    },
    { "acme/cmdmissing", cmd = { "FakeMissing" } },
    { "acme/host", keys = { { "zh", function() end } }, dependencies = { "acme/source" } },
    {
      "acme/fzfhost",
      keys = { { "zz", function() end } },
      dependencies = { { "acme/nativebin", build = "make" } },
      config = function()
        vim.g.fzfhost_setup = true
      end,
    },
    { "acme/host2", keys = { { "zk", function() end } }, dependencies = { "acme/source2" } },
    {
      "acme/guarded",
      cmd = { "GuardedCmd" },
      config = function()
        if vim.g.guarded_fail then
          error("guarded boom")
        end
      end,
    },
  },
  ["plugins.markdown"] = {
    { "acme/render", ft = "markdown", dependencies = { "acme/tsitter" } },
  },
  ["plugins.search"] = {
    { "acme/cmdbuild", build = ":FakeBuild" },
  },
  ["plugins.treesitter"] = {
    { "acme/tsitter", version = "abc123", cmd = { "TSFake" }, event = { "BufReadPre" }, build = ":TSFakeUpdate" },
  },
  ["plugins.ui"] = {
    { "acme/parent", dependencies = { { "acme/native", build = "make", lazy = true }, "acme/first" } },
  },
}
for _, file in ipairs({
  "plugins.completion", "plugins.editor", "plugins.ember", "plugins.lsp", "plugins.markdown", "plugins.search",
  "plugins.telescope", "plugins.theme", "plugins.treesitter", "plugins.ui", "plugins.which-key",
}) do
  package.loaded[file] = fixtures[file] or {}
end

local notes = {}
vim.notify = function(msg, level)
  table.insert(notes, { msg = tostring(msg), level = level })
end
local function noted(pattern)
  vim.wait(50)
  for _, note in ipairs(notes) do
    if note.msg:find(pattern) then
      return true
    end
  end
  return false
end

local added, add_opts, hook_ready_at_add
local real_add = vim.pack.add
vim.pack.add = function(specs, opts)
  added, add_opts = specs, opts
  hook_ready_at_add = #vim.api.nvim_get_autocmds({ event = "PackChanged" }) > 0
end

local systems = {}
local system_code = 0
local system_raises = false
vim.system = function(cmd, opts)
  if system_raises then
    error("ENOENT: no such file or directory (cmd): 'make'")
  end
  table.insert(systems, { cmd = cmd, cwd = opts and opts.cwd })
  return { wait = function() return { code = system_code, stderr = "boom" } end }
end

install("tsitter", record_load("tsitter"))
install("render", record_load("render"))
install("cmdbuild", "vim.api.nvim_create_user_command('FakeBuild', function() vim.g.fakebuild = (vim.g.fakebuild or 0) + 1 end, {})")
install("keyed")
install("combo", record_load("combo"))
install("depa", record_load("depa"))
install("depb", record_load("depb"))
install("solo")
install("first", "vim.g.first_loaded = 1")
install("flaky", table.concat({
  "if vim.g.loaded_flaky then return end",
  "vim.g.loaded_flaky = 1",
  "vim.g.flaky_sourced = (vim.g.flaky_sourced or 0) + 1",
}, "\n"))
local after_dir = vim.fs.joinpath(opt_dir, "flaky", "after", "plugin")
vim.fn.mkdir(after_dir, "p")
vim.fn.writefile({ "vim.g.flaky_after = (vim.g.flaky_after or 0) + 1" }, vim.fs.joinpath(after_dir, "flaky.lua"))
install("needsdep")
install("source")
vim.fn.mkdir(vim.fs.joinpath(opt_dir, "source", "after", "plugin"), "p")
vim.fn.writefile({ "vim.g.source_saw_host = require('host_api').ready" },
  vim.fs.joinpath(opt_dir, "source", "after", "plugin", "source.lua"))
install("fzfhost")
install("nativebin")
install("source2")
vim.fn.mkdir(vim.fs.joinpath(opt_dir, "source2", "after", "plugin"), "p")
vim.fn.writefile({ "vim.g.source2_saw_host = require('host2_api').ready" },
  vim.fs.joinpath(opt_dir, "source2", "after", "plugin", "source2.lua"))
install("host")
vim.fn.mkdir(vim.fs.joinpath(opt_dir, "host", "lua"), "p")
vim.fn.writefile({ "return { ready = true }" }, vim.fs.joinpath(opt_dir, "host", "lua", "host_api.lua"))
install("guarded", table.concat({
  "if vim.g.loaded_guarded then return end",
  "vim.g.loaded_guarded = 1",
  "vim.api.nvim_create_user_command('GuardedCmd', function() vim.g.guarded_ran = 1 end, {})",
}, "\n"))

local pack = require("config.pack")
pack.setup()

local function added_spec(name)
  for _, spec in ipairs(added or {}) do
    if spec.name == name then
      return spec
    end
  end
end

local function has_autocmd(group, event)
  local ok, cmds = pcall(vim.api.nvim_get_autocmds, { group = group, event = event })
  return ok and #cmds > 0
end

t.describe("registration merge", function()
  t.it("a bare dependency registered first keeps the full spec's fields", function()
    t.assert_eq(vim.fn.exists(":TSFake"), 2, "cmd stub")
    t.assert_eq(has_autocmd("etabli_pack_tsitter", "BufReadPre"), true, "event autocmd")
    t.assert_eq(added_spec("tsitter").version, "abc123", "version")
  end)

  t.it("a full spec registered first is not overridden by a later bare dependency", function()
    vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy", modeline = false })
    t.assert_eq(vim.g.first_loaded, 1, "VeryLazy event kept")
  end)

  t.it("two full specs keep the first non-nil value of each field", function()
    t.assert_eq(added_spec("solo").version, "v1.0.0", "version")
    t.assert_eq(has_autocmd("etabli_pack_solo", "InsertEnter"), true, "first event")
    t.assert_eq(has_autocmd("etabli_pack_solo", "BufEnter"), false, "second event ignored")
  end)

  t.it("dependencies of two full specs accumulate and load first", function()
    vim.g.load_order = ""
    vim.fn.maparg("zc", "n", false, true).callback()
    t.assert_eq(vim.g.load_order, "depa,depb,combo,", "load order")
  end)

  t.it("dependencies load before the plugin that needs them", function()
    vim.g.load_order = ""
    local buf = vim.api.nvim_create_buf(true, true)
    vim.api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype = "markdown"
    t.assert_eq(vim.g.load_order, "tsitter,render,", "load order")
  end)
end)

t.describe("vim.pack registration", function()
  t.it("registers every plugin, installed or not, with its version", function()
    for _, name in ipairs({ "solo", "first", "keyed", "missing", "render", "tsitter", "parent", "native" }) do
      t.assert_eq(added_spec(name) ~= nil, true, name)
    end
    t.assert_eq(added_spec("render").src, "https://github.com/acme/render", "src")
  end)

  t.it("keeps loading lazy and registers the build hook before vim.pack.add", function()
    t.assert_eq(type(add_opts.load), "function", "load callback")
    t.assert_eq(hook_ready_at_add, true, "PackChanged hook first")
  end)
end)

t.describe("keys", function()
  t.it("keeps the mapping after the first press", function()
    vim.fn.maparg("zq", "n", false, true).callback()
    vim.fn.maparg("zq", "n", false, true).callback()
    t.assert_eq(presses, 2, "presses")
  end)

  t.it("skips the action when the plugin cannot load and retries later", function()
    vim.fn.maparg("zm", "n", false, true).callback()
    t.assert_eq(missing_presses, 0, "no action without plugin")
    t.assert_eq(noted("missing is not installed"), true, "load failure notified")
    install("missing")
    vim.fn.maparg("zm", "n", false, true).callback()
    t.assert_eq(missing_presses, 1, "retry after install")
  end)
end)

t.describe("load state", function()
  t.it("a failing setup is not reported as loaded and retries", function()
    vim.g.flaky_fail = true
    vim.fn.maparg("zf", "n", false, true).callback()
    t.assert_eq(flaky_presses, 0, "no action after failed setup")
    t.assert_eq(noted("flaky setup failed"), true, "setup failure notified")
    vim.g.flaky_fail = false
    vim.fn.maparg("zf", "n", false, true).callback()
    t.assert_eq(flaky_presses, 1, "retry after fix")
    t.assert_eq(vim.g.flaky_sourced, 1, "plugin script sourced once")
    t.assert_eq(vim.g.flaky_after, 1, "after/plugin sourced once after startup")
  end)

  t.it("a dependency's after/plugin runs once the plugin needing it is loaded", function()
    vim.fn.maparg("zh", "n", false, true).callback()
    t.assert_eq(vim.g.source_saw_host, true, "after script saw the host module")
  end)

  t.it("a dependency's after/plugin waits for a failed parent to load", function()
    vim.fn.maparg("zk", "n", false, true).callback()
    t.assert_eq(vim.g.source2_saw_host, nil, "not sourced while the parent is missing")
    install("host2")
    vim.fn.mkdir(vim.fs.joinpath(opt_dir, "host2", "lua"), "p")
    vim.fn.writefile({ "return { ready = true }" }, vim.fs.joinpath(opt_dir, "host2", "lua", "host2_api.lua"))
    vim.fn.maparg("zk", "n", false, true).callback()
    t.assert_eq(vim.g.source2_saw_host, true, "sourced after the parent loaded")
  end)

  t.it("a make that cannot start is notified and the parent still sets up", function()
    system_raises = true
    local ok, err = pcall(vim.fn.maparg("zz", "n", false, true).callback)
    system_raises = false
    t.assert_eq(ok, true, "no error escapes: " .. tostring(err))
    t.assert_eq(noted("nativebin build failed:.*ENOENT"), true, "start failure notified")
    t.assert_eq(vim.g.fzfhost_setup, true, "parent setup ran")
  end)

  t.it("a failed setup through a command keeps the plugin's real command", function()
    vim.g.guarded_fail = true
    vim.cmd("GuardedCmd")
    t.assert_eq(vim.g.guarded_ran, nil, "command not run after failed setup")
    t.assert_eq(noted("guarded setup failed"), true, "setup failure notified")
    vim.g.guarded_fail = false
    vim.cmd("GuardedCmd")
    t.assert_eq(vim.g.guarded_ran, 1, "real command runs")
  end)

  t.it("a missing optional dependency is notified and does not block the plugin", function()
    vim.fn.maparg("zd", "n", false, true).callback()
    t.assert_eq(noted("absentdep is not installed"), true, "dependency failure notified")
    t.assert_eq(needsdep_presses, 1, "plugin still loads and acts")
  end)

  t.it("a command stub survives a failed load and works once installed", function()
    local ok = pcall(vim.cmd, "FakeMissing")
    t.assert_eq(ok, true, "stub does not raise")
    t.assert_eq(vim.fn.exists(":FakeMissing"), 2, "stub restored")
    install("cmdmissing", "vim.api.nvim_create_user_command('FakeMissing', function() vim.g.fake_missing_ran = 1 end, {})")
    vim.cmd("FakeMissing")
    t.assert_eq(vim.g.fake_missing_ran, 1, "real command ran")
  end)
end)

t.describe("build hook", function()
  local function changed(kind, name)
    vim.api.nvim_exec_autocmds("PackChanged", {
      pattern = vim.fs.joinpath(opt_dir, name),
      data = { kind = kind, spec = { name = name }, path = vim.fs.joinpath(opt_dir, name), active = false },
    })
  end

  t.it("runs make synchronously on install and update", function()
    changed("install", "native")
    changed("update", "native")
    t.assert_eq(#systems, 2, "make runs")
    t.assert_eq(systems[1].cmd[1], "make", "command")
    t.assert_eq(systems[1].cwd, vim.fs.joinpath(opt_dir, "native"), "cwd")
  end)

  t.it("does nothing on delete or for unknown plugins", function()
    changed("delete", "native")
    changed("install", "unknown")
    t.assert_eq(#systems, 2, "no extra make")
  end)

  t.it("notifies a failed make", function()
    system_code = 2
    changed("update", "native")
    system_code = 0
    t.assert_eq(noted("native build failed"), true, "notified")
  end)

  t.it("runs a command build on update after loading the plugin, deferred or loaded", function()
    changed("install", "cmdbuild")
    t.assert_eq(vim.g.fakebuild, nil, "not on install")
    changed("update", "cmdbuild")
    t.assert_eq(vim.g.fakebuild, 1, "deferred plugin loaded then built")
    changed("update", "cmdbuild")
    t.assert_eq(vim.g.fakebuild, 2, "already loaded plugin built")
  end)
end)

t.describe("vim.pack.add failure", function()
  t.it("notifies and keeps lazy stubs", function()
    pcall(vim.api.nvim_del_user_command, "TSFake")
    package.loaded["config.pack"] = nil
    vim.pack.add = function()
      error("lockfile unreadable")
    end
    local ok, err = pcall(require("config.pack").setup)
    t.assert_eq(ok, true, "setup survives: " .. tostring(err))
    t.assert_eq(vim.fn.exists(":TSFake"), 2, "stubs still created")
    t.assert_eq(noted("lockfile unreadable"), true, "error notified")
  end)
end)

vim.pack.add = real_add
vim.fn.delete(root, "rf")
t.summary()
