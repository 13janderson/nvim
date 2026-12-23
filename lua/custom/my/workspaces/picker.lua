-- Telescope picker over the configured projects.
local registry = require 'custom.my.workspaces.registry'
local projects = require 'custom.my.workspaces.projects'

local M = {}

local OPEN_MARKER = '● '
local OPEN_HIGHLIGHT = 'WorkspacePickerOpen'

local function ordered_entries()
  local open, closed = {}, {}
  for _, project in ipairs(projects.list()) do
    local slot = registry.find_root(project.root)
    local item = { project = project, slot = slot }
    if slot then
      table.insert(open, item)
    else
      table.insert(closed, item)
    end
  end

  local function last_used(item)
    local ws = item.slot and registry.slots[item.slot]
    return ws and ws.last_used or 0
  end

  -- Telescope's default descending strategy displays rank 1 at the bottom,
  -- so put the most recently used open workspace first.
  table.sort(open, function(a, b)
    local ua, ub = last_used(a), last_used(b)
    if ua == ub then
      return a.project.root < b.project.root
    end
    return ua > ub
  end)

  local ordered = {}
  for _, item in ipairs(open) do
    table.insert(ordered, item)
  end
  for _, item in ipairs(closed) do
    table.insert(ordered, item)
  end
  for i, item in ipairs(ordered) do
    item.rank = i
  end
  return ordered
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

  -- Match the accent color used for the active workspace in the tabline.
  vim.api.nvim_set_hl(0, OPEN_HIGHLIGHT, { link = 'Special' })

  local sorter = conf.generic_sorter {}
  local base_scoring = sorter.scoring_function
  sorter.scoring_function = function(self, prompt, line, entry, cb_add, cb_filter)
    if prompt == '' and entry.rank then
      return entry.rank
    end
    return base_scoring(self, prompt, line, entry, cb_add, cb_filter)
  end

  pickers
    .new({}, {
      prompt_title = 'Workspaces',
      finder = finders.new_table {
        results = ordered_entries(),
        entry_maker = function(item)
          local project = item.project
          return {
            value = project,
            display = function()
              if item.slot then
                return OPEN_MARKER .. project.name, {
                  { { 0, #OPEN_MARKER }, OPEN_HIGHLIGHT },
                }
              end
              return project.name
            end,
            ordinal = project.name,
            rank = item.rank,
          }
        end,
      },
      sorter = sorter,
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
