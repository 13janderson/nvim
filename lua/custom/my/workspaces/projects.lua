-- Merges the tracked project defaults with the per-machine list, keyed by
-- normalized path. Paths containing glob characters expand to the matching
-- directories; names and keys only apply to literal paths.
local registry = require 'custom.my.workspaces.registry'

local M = {}

local function entries(name)
  local files = vim.api.nvim_get_runtime_file('lua/custom/my/workspaces/' .. name .. '.lua', false)
  if #files == 0 then
    return {}
  end
  return require('custom.my.workspaces.' .. name)
end

local function has_glob(path)
  return path:find '[*?%[]' ~= nil
end

local function expand_path(path)
  if not has_glob(path) then
    return { path }
  end

  local matches = vim.tbl_filter(function(match)
    return vim.fn.isdirectory(match) == 1
  end, vim.fn.glob(path, true, true))

  table.sort(matches, function(a, b)
    local la, lb = a:lower(), b:lower()
    if la == lb then
      return a < b
    end
    return la < lb
  end)
  return matches
end

function M.list()
  local items, by_root = {}, {}
  for _, name in ipairs { 'projects_defaults', 'projects_local' } do
    for _, entry in ipairs(entries(name)) do
      if type(entry) == 'table' and entry.path then
        local glob = has_glob(entry.path)
        for _, path in ipairs(expand_path(entry.path)) do
          local root = registry.normalize(path)
          local item = by_root[root]
          if not item then
            item = { root = root, name = vim.fs.basename(root) }
            by_root[root] = item
            table.insert(items, item)
          end
          if not glob then
            item.name = entry.name or item.name
            item.key = entry.key or item.key
          end
        end
      end
    end
  end
  return items
end

return M
