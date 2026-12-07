#!/usr/bin/env nvim

local t = require("tests.helpers")
local projects = require("config.projects")

local notes = {}
vim.notify = function(msg)
  table.insert(notes, tostring(msg))
end

local start_dir = vim.fn.getcwd()
local project = vim.fn.tempname()
vim.fn.mkdir(project, "p")
vim.fn.writefile({ "{}" }, project .. "/package.json")

t.describe("project switch", function()
  t.it("refuses to switch while a buffer is modified", function()
    local buf = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "unsaved" })
    t.assert_eq(vim.bo[buf].modified, true, "buffer modified")

    projects.open_project(project)
    t.assert_eq(vim.fn.getcwd(), start_dir, "cwd kept")
    t.assert_eq(notes[#notes], "Save or close modified buffers before switching projects", "warning")
  end)

  t.it("switches once the buffer is no longer modified", function()
    vim.bo.modified = false
    pcall(projects.open_project, project)
    t.assert_eq(vim.fn.getcwd(), vim.fs.normalize(vim.uv.fs_realpath(project)), "cwd switched")
  end)
end)

vim.fn.delete(project, "rf")
t.summary()
