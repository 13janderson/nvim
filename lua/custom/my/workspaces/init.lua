-- Workspaces: one numbered slot per project root, each owning its own tabs.
-- See config.lua for the server socket and bin/nvim-ws for the entry point.
local config = require 'custom.my.workspaces.config'
local registry = require 'custom.my.workspaces.registry'
local keys = require 'custom.my.workspaces.keys'
local picker = require 'custom.my.workspaces.picker'
local quit = require 'custom.my.workspaces.quit'
local lsp = require 'custom.my.workspaces.lsp'
local scratch = require 'custom.my.workspaces.scratch'
require 'custom.my.workspaces.terminals'

local M = {}

-- Called over RPC by bin/nvim-ws.
M.open_files = registry.open_files

-- Renaming first means invocations that land mid-drain go into a fresh queue.
local function drain_pending()
  local draining = config.pending .. '.draining'
  if not vim.uv.fs_rename(config.pending, draining) then
    return
  end
  for _, line in ipairs(vim.fn.readfile(draining)) do
    local fields = vim.split(line, '\t', { plain = true })
    local cwd = table.remove(fields, 1)
    registry.open_files(fields, cwd)
  end
  vim.fn.delete(draining)
end

function M.setup()
  vim.o.showtabline = 2
  local tabline = require 'custom.my.workspaces.tabline'
  tabline.setup_highlights()
  vim.o.tabline = "%!v:lua.require'custom.my.workspaces.tabline'.render()"

  -- Workspace tabs used to live in winbar, which repeats in every window.
  vim.o.winbar = ''
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local winbar = vim.api.nvim_get_option_value('winbar', { win = win })
    if winbar:find('workspaces.tabline', 1, true) then
      vim.api.nvim_set_option_value('winbar', '', { win = win })
    end
  end

  registry.on_remove(lsp.on_workspace_removed)
  registry.on_remove(scratch.on_workspace_removed)
  registry.setup_autocmds()
  scratch.setup()
  keys.setup()

  if config.is_server() then
    quit.setup()

    -- A fresh server has no workspaces yet, so offer the picker on first attach.
    vim.api.nvim_create_autocmd('UIEnter', {
      callback = function()
        vim.schedule(function()
          drain_pending()
          if registry.count() == 0 then
            picker.open()
          end
        end)
      end,
    })
  end
end

return M
