-- In the workspace server, quitting detaches the UI instead of killing every
-- shell. `q!` and `qa!` are untouched and still quit for real.
local M = {}

local function termcodes(str)
  return vim.api.nvim_replace_termcodes(str, true, false, true)
end

local function window_count()
  local n = 0
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    n = n + #vim.api.nvim_tabpage_list_wins(tab)
  end
  return n
end

-- Detach regardless of window count.
local always = {
  qa = 'detach',
  qall = 'detach',
  quitall = 'detach',
  wqa = 'wall | detach',
  wqall = 'wall | detach',
  xa = 'wall | detach',
  xall = 'wall | detach',
}

-- Detach only when this is the sole window.
local last = {
  q = 'detach',
  quit = 'detach',
  wq = 'update | detach',
  x = 'update | detach',
  exit = 'update | detach',
}

function M.setup()
  -- Matches on the whole command line, so `q!` and `qa!` never match.
  vim.keymap.set('c', '<CR>', function()
    local action
    if vim.fn.getcmdtype() == ':' then
      local cmd = vim.fn.getcmdline()
      action = always[cmd] or (last[cmd] and window_count() == 1 and last[cmd])
    end
    if action then
      return termcodes('<C-u>' .. action .. '<CR>')
    end
    return termcodes '<CR>'
  end, { expr = true, desc = 'Detach instead of quitting the workspace server' })

  vim.keymap.set('n', 'ZZ', function()
    if window_count() == 1 then
      vim.cmd 'update | detach'
    else
      vim.cmd 'x'
    end
  end, { desc = 'Save and detach, or save and close the window' })
end

return M
