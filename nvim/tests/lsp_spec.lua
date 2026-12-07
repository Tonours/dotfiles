#!/usr/bin/env nvim

local t = require("tests.helpers")
local lsp = require("config.lsp")

local root = vim.fn.tempname()

local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(type(lines) == "table" and lines or { lines }, path)
end

local function executable(path)
  write(path, { "#!/bin/sh", "exit 0" })
  vim.uv.fs_chmod(path, 493)
end

local function typescript_install(prefix, version)
  local package_dir = vim.fs.joinpath(prefix, "lib", "node_modules", "typescript")
  executable(vim.fs.joinpath(package_dir, "bin", "tsc"))
  write(vim.fs.joinpath(package_dir, "package.json"), vim.json.encode({ name = "typescript", version = version }))
  vim.fn.mkdir(vim.fs.joinpath(prefix, "bin"), "p")
  vim.uv.fs_symlink(vim.fs.joinpath(package_dir, "bin", "tsc"), vim.fs.joinpath(prefix, "bin", "tsc"))
  return vim.fs.joinpath(prefix, "bin")
end

local function with_path(dirs, fn)
  local saved = vim.env.PATH
  vim.env.PATH = table.concat(dirs, ":")
  local ok, err = pcall(fn)
  vim.env.PATH = saved
  if not ok then
    error(err, 0)
  end
end

local ts7 = typescript_install(vim.fs.joinpath(root, "ts7"), "7.0.2")
local ts6 = typescript_install(vim.fs.joinpath(root, "ts6"), "6.0.3")
local shim_dir = vim.fs.joinpath(root, "shims")
executable(vim.fs.joinpath(shim_dir, "tsc"))
local tsrs_dir = vim.fs.joinpath(root, "tsrs")
executable(vim.fs.joinpath(tsrs_dir, "tsrs"))
local empty_dir = vim.fs.joinpath(root, "empty")
vim.fn.mkdir(empty_dir, "p")

t.describe("TypeScript server selection", function()
  t.it("prefers tsrs on PATH", function()
    with_path({ tsrs_dir, ts7 }, function()
      t.assert_eq(lsp.ts_command(), vim.fs.joinpath(tsrs_dir, "tsrs"), "command")
    end)
  end)

  t.it("uses the tsc link of TypeScript 7 as found on PATH", function()
    with_path({ ts7 }, function()
      t.assert_eq(lsp.ts_command(), vim.fs.joinpath(ts7, "tsc"), "command")
    end)
  end)

  t.it("refuses TypeScript 6 first on PATH and says why", function()
    with_path({ ts6, ts7 }, function()
      local command, reason = lsp.ts_command()
      t.assert_eq(command, nil, "command")
      t.assert_eq(reason:find("TypeScript 6", 1, true) ~= nil, true, "reason: " .. tostring(reason))
    end)
  end)

  t.it("accepts a shim without a readable typescript manifest", function()
    with_path({ shim_dir }, function()
      t.assert_eq(lsp.ts_command(), vim.fs.joinpath(shim_dir, "tsc"), "command")
    end)
  end)

  t.it("returns nothing when neither tsrs nor tsc exists", function()
    with_path({ empty_dir }, function()
      local command, reason = lsp.ts_command()
      t.assert_eq(command, nil, "command")
      t.assert_eq(type(reason), "string", "reason")
    end)
  end)

  t.it("reports unknown servers as unavailable", function()
    t.assert_eq(lsp.server_is_available("not_a_server"), false, "unknown")
  end)
end)

t.describe("prettier detection", function()
  local function project(name, files)
    local dir = vim.fs.joinpath(root, "prettier", name)
    for path, content in pairs(files) do
      write(vim.fs.joinpath(dir, path), content)
    end
    return dir
  end

  t.it("finds a prettier dependency in an ancestor past a manifest without prettier", function()
    local dir = project("mono", {
      ["package.json"] = vim.json.encode({ devDependencies = { prettier = "^3" } }),
      ["pkg/package.json"] = vim.json.encode({ name = "pkg" }),
    })
    t.assert_eq(lsp.uses_prettier(vim.fs.joinpath(dir, "pkg", "a.ts")), true, "ancestor dependency")
  end)

  t.it("finds a package.json prettier key", function()
    local dir = project("key", { ["package.json"] = vim.json.encode({ prettier = { semi = false } }) })
    t.assert_eq(lsp.uses_prettier(vim.fs.joinpath(dir, "a.ts")), true, "prettier key")
  end)

  t.it("finds a prettier config file", function()
    local rc = project("rc", { [".prettierrc.json"] = "{}" })
    local cfg = project("cfg", { ["prettier.config.mjs"] = "export default {}" })
    t.assert_eq(lsp.uses_prettier(vim.fs.joinpath(rc, "a.ts")), true, ".prettierrc")
    t.assert_eq(lsp.uses_prettier(vim.fs.joinpath(cfg, "a.ts")), true, "prettier.config")
  end)

  t.it("ignores files that only look like a prettier config", function()
    local bak = project("bak", { [".prettierrc.bak"] = "{}", ["prettier.config.old"] = "" })
    t.assert_eq(lsp.uses_prettier(vim.fs.joinpath(bak, "a.ts")), false, "backup names")
  end)

  t.it("accepts typescript configs and ignores a directory or a broken link", function()
    local mts = project("mts", { [".prettierrc.mts"] = "export default {}" })
    t.assert_eq(lsp.uses_prettier(vim.fs.joinpath(mts, "a.ts")), true, ".prettierrc.mts")
    local odd = project("odd", {})
    vim.fn.mkdir(vim.fs.joinpath(odd, ".prettierrc"), "p")
    vim.uv.fs_symlink(vim.fs.joinpath(odd, "absent"), vim.fs.joinpath(odd, "prettier.config.js"))
    t.assert_eq(lsp.uses_prettier(vim.fs.joinpath(odd, "a.ts")), false, "directory and broken link")
  end)

  t.it("skips invalid, null and scalar manifests", function()
    local dir = project("bad", {
      ["package.json"] = vim.json.encode({ dependencies = { prettier = "^3" } }),
      ["null/package.json"] = "null",
      ["scalar/package.json"] = vim.json.encode({ dependencies = "prettier", devDependencies = vim.NIL }),
      ["broken/package.json"] = "{ not json",
    })
    for _, sub in ipairs({ "null", "scalar", "broken" }) do
      t.assert_eq(lsp.uses_prettier(vim.fs.joinpath(dir, sub, "a.ts")), true, sub)
    end
  end)

  t.it("returns false without any marker and for unnamed buffers", function()
    local dir = project("plain", { ["package.json"] = vim.json.encode({ devDependencies = { eslint = "^9" } }) })
    t.assert_eq(lsp.uses_prettier(vim.fs.joinpath(dir, "b.ts")), false, "no prettier")
    t.assert_eq(lsp.uses_prettier(""), false, "unnamed")
  end)
end)

t.describe("prettier formatters", function()
  local dir = vim.fs.joinpath(root, "prettier", "fts")
  write(vim.fs.joinpath(dir, "package.json"), vim.json.encode({ devDependencies = { prettier = "^3" } }))

  local function formatters(file, filetype)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_name(buf, vim.fs.joinpath(dir, file))
    vim.bo[buf].filetype = filetype
    local result = lsp.prettier_formatters(buf)
    vim.api.nvim_buf_delete(buf, { force = true })
    return table.concat(result, ",")
  end

  t.it("selects prettier for its filetypes in a prettier project", function()
    t.assert_eq(formatters("a.ts", "typescript"), "prettier", "typescript")
    t.assert_eq(formatters("a.hbs", "html.handlebars"), "prettier", "html.handlebars")
  end)

  t.it("keeps compound glimmer filetypes out", function()
    t.assert_eq(formatters("a.gts", "typescript.glimmer"), "", "typescript.glimmer")
    t.assert_eq(formatters("a.gjs", "javascript.glimmer"), "", "javascript.glimmer")
  end)
end)

vim.fn.delete(root, "rf")
t.summary()
