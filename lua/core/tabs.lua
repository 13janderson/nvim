vim.keymap.set('n', '<M-l>', 'gt')
vim.keymap.set('n', '<M-h>', 'gT')

vim.keymap.set('n', '<M-a>', function()
  vim.cmd 'tabe'
end)

vim.keymap.set('n', '<M-c>', function()
  vim.cmd 'tabc'
end)

-- I could be the goat
for i = 1, 10, 1 do
  vim.keymap.set('n', string.format('<M-%d>', i), function() vim.cmd(string.format('tabn %d', i)) end)
end

-- Like C-W-o (:only)
vim.keymap.set('n', '<C-t>o', function()
  vim.cmd 'tabm 0'
  local tabs = #vim.api.nvim_list_tabpages()
  for i = tabs, 2, -1 do
    vim.cmd('tabc ' .. i)
  end
end)
