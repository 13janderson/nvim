local M = {}

-- Socket the workspace server listens on. bin/nvim-ws must use the same path.
M.socket = vim.env.NVIM_WS_SOCK or '/tmp/nvim.sock'

function M.is_server()
  return vim.v.servername == M.socket
end

return M
