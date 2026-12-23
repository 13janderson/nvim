-- Merges the tracked project defaults with the per-machine list, keyed by
-- normalized path.
local registry = require 'custom.my.workspaces.registry'

local M = {}

local function entries(name)
  local files = vim.api.nvim_get_runtime_file('lua/custom/my/workspaces/' .. name .. '.lua', false)
  if #files == 0 then
    return {}
  end
  return require('custom.my.workspaces.' .. name)
end

function M.list()
  local items, by_root = {}, {}
  for _, name in ipairs { 'projects_defaults', 'projects_local' } do
    for _, entry in ipairs(entries(name)) do
      if type(entry) == 'table' and entry.path then
        local root = registry.normalize(entry.path)
        local item = by_root[root]
        if not item then
          item = { root = root, name = vim.fs.basename(root) }
          by_root[root] = item
          table.insert(items, item)
        end
        item.name = entry.name or item.name
        item.key = entry.key or item.key
      end
    end
  end
  return items
end

return M
