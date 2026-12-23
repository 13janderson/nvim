-- Telescope picker over the configured projects.
local registry = require 'custom.my.workspaces.registry'
local projects = require 'custom.my.workspaces.projects'

local M = {}

local function display_path(path)
  local home = vim.env.HOME
  if home and vim.startswith(path, home) then
    return '~' .. path:sub(#home + 1)
  end
  return path
end

-- `opts.slot` puts a newly opened workspace into that slot.
function M.open(opts)
  opts = opts or {}
  if not pcall(require, 'telescope') then
    vim.notify('telescope.nvim is required for the project picker', vim.log.levels.WARN)
    return
  end

  local pickers = require 'telescope.pickers'
  local finders = require 'telescope.finders'
  local conf = require('telescope.config').values
  local actions = require 'telescope.actions'
  local action_state = require 'telescope.actions.state'

  pickers
    .new({}, {
      prompt_title = 'Workspaces',
      finder = finders.new_table {
        results = projects.list(),
        entry_maker = function(project)
          return {
            value = project,
            display = string.format('%s  %s', project.name, display_path(project.root)),
            ordinal = project.name .. ' ' .. project.root,
          }
        end,
      },
      sorter = conf.generic_sorter {},
      attach_mappings = function(bufnr)
        actions.select_default:replace(function()
          local selection = action_state.get_selected_entry()
          actions.close(bufnr)
          if selection then
            registry.open_or_switch(selection.value.root, opts.slot)
          end
        end)
        return true
      end,
    })
    :find()
end

return M
