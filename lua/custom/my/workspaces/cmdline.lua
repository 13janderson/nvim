-- Command-line <CR> for the workspace module. A rewriter gets the typed command
-- and returns the command to run instead, or nil to leave it alone.
local M = {}

local rewriters = {}

local function termcodes(str)
  return vim.api.nvim_replace_termcodes(str, true, false, true)
end

function M.add(rewriter)
  table.insert(rewriters, rewriter)
end

function M.setup()
  vim.keymap.set('c', '<CR>', function()
    if vim.fn.getcmdtype() == ':' then
      local cmd = vim.fn.getcmdline()
      for _, rewrite in ipairs(rewriters) do
        local rewritten = rewrite(cmd)
        if rewritten then
          return termcodes('<C-u>' .. rewritten .. '<CR>')
        end
      end
    end
    return termcodes '<CR>'
  end, { expr = true, desc = 'Workspace command-line rewrites' })
end

return M
