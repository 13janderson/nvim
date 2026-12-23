-- <C-Space> is the workspace prefix, matching the tmux bindings it replaces.
local registry = require 'custom.my.workspaces.registry'
local picker = require 'custom.my.workspaces.picker'
local projects = require 'custom.my.workspaces.projects'
local cmdline = require 'custom.my.workspaces.cmdline'

local M = {}

local PREFIX = '<C-Space>'

local reserved = { h = true, l = true, p = true, n = true, w = true }
for d = 0, 9 do
  reserved[tostring(d)] = true
end

local function map(lhs, rhs, desc)
  vim.keymap.set({ 'n', 't' }, PREFIX .. lhs, rhs, { desc = desc })
end

local function go_to(n)
  return function()
    if registry.slots[n] then
      registry.switch(n)
    else
      picker.open { slot = n }
    end
  end
end

-- Tabs within the active workspace. Outside a workspace they fall back to the native commands.
local function tab_move(native, step)
  return function()
    if not registry.step_tab(0, step) then
      vim.cmd(native)
    end
  end
end

local function tab_go(n)
  return function()
    if not registry.go_to_tab(n) then
      vim.cmd(n .. 'tabnext')
    end
  end
end

-- :tabmove reorders the active workspace's tabs, the same way it reorders
-- native tabpages. Only applies while the current tab belongs to a workspace.
local function tabm_rewrite(cmd)
  local range, suffix, arg = cmd:match '^%s*([%d%.%$%+%-]*)tabm(%a*)%s*(.-)%s*$'
  if not range or ('ove'):sub(1, #suffix) ~= suffix then
    return nil
  end
  if not registry.slot_of_tab(vim.api.nvim_get_current_tabpage()) then
    return nil
  end
  local spec = range ~= '' and range or arg
  return ("lua require'custom.my.workspaces.registry'.move_tab(%q)"):format(spec)
end

function M.setup()
  cmdline.setup()
  cmdline.add(tabm_rewrite)

  for n = 1, 10 do
    map(tostring(n % 10), go_to(n), 'Workspace ' .. n)
  end

  map('h', function()
    registry.step(-1)
  end, 'Previous workspace')
  map('l', function()
    registry.step(1)
  end, 'Next workspace')
  map('p', registry.last, 'Last workspace')
  map('n', registry.new_tab, 'New terminal tab')
  map('w', registry.close_tab, 'Close tab')

  -- Send a literal Ctrl-Space to the terminal, as tmux's `send-prefix` did.
  vim.keymap.set('t', PREFIX .. PREFIX, function()
    if vim.bo.buftype == 'terminal' then
      vim.api.nvim_chan_send(vim.bo.channel, '\0')
    end
  end, { desc = 'Send literal Ctrl-Space' })

  for _, project in ipairs(projects.list()) do
    if project.key then
      if reserved[project.key] then
        vim.notify(('Project %s: key %s is reserved'):format(project.name, project.key), vim.log.levels.WARN)
      else
        map(project.key, function()
          registry.open_or_switch(project.root)
        end, 'Project: ' .. project.name)
      end
    end
  end

  vim.keymap.set('n', '<C-f>', function()
    picker.open()
  end, { desc = 'Find project' })

  vim.keymap.set('n', '<M-h>', tab_move('tabprevious', -1), { desc = 'Previous tab in workspace' })
  vim.keymap.set('n', '<M-l>', tab_move('tabnext', 1), { desc = 'Next tab in workspace' })
  for n = 1, 10 do
    vim.keymap.set('n', '<M-' .. (n % 10) .. '>', tab_go(n), { desc = 'Tab ' .. n .. ' in workspace' })
  end
  vim.keymap.set('n', '<M-t>', function()
    vim.cmd.tabnew()
  end, { desc = 'New buffer tab' })
  vim.keymap.set('n', '<M-c>', registry.close_tab, { desc = 'Close tab' })
  vim.keymap.set('n', '<C-t>o', registry.close_others, { desc = 'Close other tabs in workspace' })
end

return M
