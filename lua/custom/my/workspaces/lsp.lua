-- Stops language servers rooted in a workspace that just closed. Servers
-- rooted in a subdirectory of a workspace that's still open are kept.
local M = {}

local function within(path, root)
  return path == root or vim.startswith(path, root .. '/')
end

function M.on_workspace_removed(root, remaining)
  for _, client in ipairs(vim.lsp.get_clients()) do
    local dir = client.root_dir or (client.config and client.config.root_dir)
    if dir and within(dir, root) then
      local covered = false
      for _, other in ipairs(remaining) do
        if within(dir, other) then
          covered = true
          break
        end
      end
      if not covered then
        client:stop()
      end
    end
  end
end

return M
