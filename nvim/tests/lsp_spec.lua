#!/usr/bin/env nvim
--- Tests for config.lsp: TypeScript server selection.
--- Run: nvim/tests/run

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

-- Fake npm global layout: <prefix>/lib/node_modules/typescript/{bin/tsc,package.json} and <prefix>/bin/tsc -> link.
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

vim.fn.delete(root, "rf")
t.summary()
