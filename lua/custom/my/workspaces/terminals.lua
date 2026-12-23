-- Shell, opencode and lazydocker toggles. Each keeps one terminal per workspace.
local registry = require 'custom.my.workspaces.registry'
local toggle = require 'custom.my.workspaces.toggle'

local shell = toggle.new {}

local opencode = toggle.new {
  cmd = "$SHELL -c 'opencode -c || opencode'",
  buffer_keymaps = {
    n = {
      { '<C-k>', 'i<PageUp><C-\\><C-n>', { desc = 'Scroll up' } },
      { '<C-j>', 'i<PageDown><C-\\><C-n>', { desc = 'Scroll down' } },
      { '<C-u>', 'i<C-PageUp><C-\\><C-n>', { desc = 'Half page up' } },
      { '<C-d>', 'i<C-PageDown><C-\\><C-n>', { desc = 'Half page down' } },
      { 'gg', 'i<Home><C-\\><C-n>', { desc = 'Jump to first message' } },
      { 'G', 'i<End><C-\\><C-n>', { desc = 'Jump to last message' } },
    },
  },
}

local lazydocker = toggle.new {
  cmd = 'lazydocker',
  force_vsplit = true,
  new_tab = true,
  precheck = function()
    if vim.fn.executable 'lazydocker' == 0 then
      vim.notify(
        'lazydocker not found. Install it: https://github.com/jesseduffield/lazydocker',
        vim.log.levels.WARN
      )
      return false
    end
    return true
  end,
}

-- Each toggle's sibling decides whether a split can sit beside it.
shell.sibling = opencode
opencode.sibling = shell
lazydocker.sibling = shell

local function map(lhs, fn, desc)
  vim.keymap.set('n', lhs, fn, { remap = false, desc = desc })
end

map('<C-s>', function()
  shell:toggle(vim.v.count, false)
end, 'Toggle shell')
map("'<C-s>", function()
  shell:toggle(vim.v.count, true)
end, 'Bring shell here')
map('<C-x>', function()
  opencode:toggle(vim.v.count, false)
end, 'Toggle opencode')
map("'<C-x>", function()
  opencode:toggle(vim.v.count, true)
end, 'Bring opencode here')
map('D', function()
  lazydocker:toggle(vim.v.count, false)
end, 'Toggle lazydocker')
map("'D", function()
  lazydocker:toggle(vim.v.count, true)
end, 'Bring lazydocker here')

-- Send the selected lines to this workspace's opencode terminal.
vim.keymap.set('v', 'O', function()
  local start_line = vim.fn.line "'<"
  local end_line = vim.fn.line "'>"
  local lines = vim.api.nvim_buf_get_lines(0, start_line - 1, end_line, false)

  if #lines == 0 then
    vim.notify('No lines selected')
    return
  end

  local filename = vim.fn.expand '%:p'
  if filename == '' then
    filename = '[unnamed]'
  end

  local context = string.format('File: %s (lines %d-%d)\n', filename, start_line, end_line)
  local text = context .. table.concat(lines, '\n') .. '\n'

  local info = opencode.by_scope[registry.scope_root()]
  local chan
  if info and info.bufnr > 0 and vim.api.nvim_buf_is_valid(info.bufnr) then
    chan = vim.bo[info.bufnr].channel
  end
  if not chan or chan <= 0 then
    vim.notify('No OpenCode terminal found for this worktree', vim.log.levels.WARN)
    return
  end

  vim.fn.chansend(chan, text)
  vim.notify(('Sent %d lines from %s (%d-%d) to OpenCode'):format(#lines, filename, start_line, end_line))
end, { desc = 'Send selected lines to OpenCode' })

-- Wipe terminals on exit so they don't leak into sessions.
vim.api.nvim_create_autocmd('VimLeavePre', {
  callback = function()
    for _, t in ipairs { shell, opencode, lazydocker } do
      t:wipe_all()
    end
  end,
})

return { shell = shell, opencode = opencode, lazydocker = lazydocker }
