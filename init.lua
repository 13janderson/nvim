--[[
--
o====================================================================
=====================================================================
=====================================================================
========                                    .-----.          ========
========         .----------------------.   | === |          ========
========         |.-""""""""""""""""""-.|   |-----|          ========
========         ||                    ||   | === |          ========
========         ||   KICKSTART.NVIM   ||   |-----|          ========
========         ||                    ||   | === |          ========
========         ||                    ||   |-----|          ========
========         ||:Tutor              ||   |:::::|          ========
========         |'-..................-'|   |____o|          ========
========        `"")----------------(""`   ___________      ========
========        /::::::::::|  |::::::::::\  \ no mouse \     ========
========       /:::========|  |==hjkl==:::\  \ required \    ========
========      '""""""""""""'  '""""""""""""'  '""""""""""'   ========
========                                                     ========
=====================================================================
=====================================================================
--
--]]
vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

local foo = 1

require 'globals'
require 'core.options'
require 'core.keymaps'
require 'core.autocmds'
require 'core.terminal'
require 'core.tabs'
require 'core.folds'
require 'core.quickfix'
require 'custom.my.ctrl_s_shell'
require 'custom.my.ephemeral_term'
require 'custom.my.mistakes'
require 'custom.my.split_new_buffer'
require 'custom.my.capture'
require 'custom.my.repeat'

require('vim._core.ui2').enable {}

local lazypath = vim.fn.stdpath 'data' .. '/lazy/lazy.nvim'
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = 'https://github.com/folke/lazy.nvim.git'
  local out = vim.fn.system { 'git', 'clone', '--filter=blob:none', '--branch=stable', lazyrepo, lazypath }
  if vim.v.shell_error ~= 0 then
    error('Error cloning lazy.nvim:\n' .. out)
  end
end
vim.opt.rtp:prepend(lazypath)

require('lazy').setup({ { import = 'custom/plugins' } }, { change_detection = { enabled = true, notify = false } })
