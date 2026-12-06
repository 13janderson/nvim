vim.fn.setreg("p", 'yiw}kofmt.Printf()i""hpa: %v\\nla, paok_', 'c')
vim.fn.setreg("o", 'yiwofmt.Printf()i""hpa: %v\\nla, pa_', 'c')
-- appends to o - not what we want
-- vim.fn.setreg("O", 'yiwOfmt.Printf()i""hpa: %s\\nla, pa_', 'c')
vim.fn.setreg("e", 'yiwoif pa != nil{\n}', 'c')
vim.keymap.set('n', '<leader>dt', function()
  require('dap-go').debug_test()
end, { buffer = true, desc = 'DAP: Debug nearest Go test' })
