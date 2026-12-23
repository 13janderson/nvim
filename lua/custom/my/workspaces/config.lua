local M = {}

-- Socket the workspace server listens on. bin/nvim-ws must use the same path.
M.socket = vim.env.NVIM_WS_SOCK or '/tmp/nvim.sock'

-- Files queued by bin/nvim-ws, one tab-separated line per invocation (cwd, then
-- paths). Opened when a UI attaches, so the launcher doesn't wait on them.
M.pending = M.socket .. '.pending'

function M.is_server()
  return vim.v.servername == M.socket
end

return M
