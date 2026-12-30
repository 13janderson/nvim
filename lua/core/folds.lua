vim.opt.foldmethod = "indent"
vim.opt.foldenable = false
vim.opt.foldlevel = 99
vim.keymap.set('n', '[f', 'zk', { desc = 'Previous fold' })
vim.keymap.set('n', ']f', 'zj', { desc = 'Next fold' })
