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
          if registry.count() == 0 then
            picker.open()
          end
        end)
      end,
    })
  end
end

return M
