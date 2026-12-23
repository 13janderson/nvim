-- One scratch pad per workspace (or the current directory outside a
-- workspace). Toggling shows it in a split above the current window and
-- toggling again hides it.
local registry = require 'custom.my.workspaces.registry'

local M = {}

local SCRATCH_NAME = 'scratch.md'
local SCRATCH_MIN_HEIGHT = 5
local SCRATCH_MAX_HEIGHT = 15
local SCRATCH_BOTTOM_PADDING = 2

local function scratch_height(bufnr)
  local lines = vim.api.nvim_buf_line_count(bufnr)
  local height = lines
  if lines >= SCRATCH_MIN_HEIGHT then
    height = height + SCRATCH_BOTTOM_PADDING
  end
  height = math.max(SCRATCH_MIN_HEIGHT, math.min(SCRATCH_MAX_HEIGHT, height))
  local available = math.max(1, vim.o.lines - vim.o.cmdheight - 2)
  return math.min(height, available)
end

local function tab_normal_window_count(tab)
  local count = 0
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
    if vim.api.nvim_win_get_config(win).relative == '' then
      count = count + 1
    end
  end
  return count
end

-- Height changes on a window beside another one propagate up the layout and
-- can shrink the whole screen, so only stacked windows are resized.
local function stacked_in_column(win)
  local function search(node, parent)
    if node[1] == 'leaf' then
      return node[2] == win and parent == 'col'
    end
    for _, child in ipairs(node[2]) do
      if search(child, node[1]) then
        return true
      end
    end
    return false
  end
  local tabnr = vim.api.nvim_tabpage_get_number(vim.api.nvim_win_get_tabpage(win))
  return search(vim.fn.winlayout(tabnr), nil)
end

local function resize_scratch(bufnr)
  local height = scratch_height(bufnr)
  for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
    local tab = vim.api.nvim_win_get_tabpage(win)
    if vim.api.nvim_win_get_config(win).relative == '' and tab_normal_window_count(tab) > 1 and stacked_in_column(win) and vim.api.nvim_win_get_height(win) ~= height then
      pcall(vim.api.nvim_win_set_height, win, height)
    end
  end
end

local function close_scratch_windows(bufnr)
  local wins = vim.fn.win_findbuf(bufnr)
  for _, win in ipairs(wins) do
    local tab = vim.api.nvim_win_get_tabpage(win)
    if vim.api.nvim_win_get_config(win).relative == '' and tab_normal_window_count(tab) <= 1 then
      local ok, previous_buf = pcall(vim.api.nvim_win_get_var, win, 'workspace_scratch_prev')
      if ok and previous_buf and previous_buf ~= bufnr and vim.api.nvim_buf_is_valid(previous_buf) then
        vim.api.nvim_win_set_buf(win, previous_buf)
      else
        vim.api.nvim_win_call(win, function()
          vim.cmd 'enew'
        end)
      end
    else
      pcall(vim.api.nvim_win_close, win, true)
    end
  end
end

local function setup_scratch_resize(bufnr)
  if vim.b[bufnr].workspace_scratch_resize then
    return
  end
  vim.b[bufnr].workspace_scratch_resize = true
  vim.api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI', 'TextChangedP', 'InsertLeave' }, {
    buffer = bufnr,
    callback = function()
      vim.schedule(function()
        resize_scratch(bufnr)
      end)
    end,
  })
end

local function scratch_root()
  return vim.fs.normalize(registry.scope_root())
end

local function scratch_buffers()
  local buffers = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and vim.b[buf].workspace_scratch then
      table.insert(buffers, buf)
    end
  end
  return buffers
end

local function save_scratch(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or not vim.b[bufnr].workspace_scratch then
    return
  end
  if vim.bo[bufnr].modified then
    vim.api.nvim_buf_call(bufnr, function()
      vim.cmd 'silent! write'
    end)
  end
end

local function find_scratch_buffer(path)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_get_name(buf) == path then
      return buf
    end
  end
end

local function toggle()
  local root = scratch_root()
  local scratch_path = vim.fs.joinpath(root, SCRATCH_NAME)
  local existing_bufnr = find_scratch_buffer(scratch_path)

  if existing_bufnr then
    local current_tab = vim.api.nvim_get_current_tabpage()
    local open_in_current_tab = false
    for _, win in ipairs(vim.fn.win_findbuf(existing_bufnr)) do
      if vim.api.nvim_win_get_tabpage(win) == current_tab then
        open_in_current_tab = true
        break
      end
    end

    close_scratch_windows(existing_bufnr)
    if open_in_current_tab then
      return
    end
  end

  local bufnr = existing_bufnr or vim.fn.bufadd(scratch_path)
  local previous_buf = vim.api.nvim_get_current_buf()
  local previous_win = vim.api.nvim_get_current_win()
  vim.fn.bufload(bufnr)
  vim.bo[bufnr].buftype = ''
  vim.bo[bufnr].swapfile = false
  vim.bo[bufnr].buflisted = false
  vim.bo[bufnr].bufhidden = 'hide'
  vim.bo[bufnr].filetype = 'markdown'
  vim.b[bufnr].workspace_scratch = root
  setup_scratch_resize(bufnr)
  vim.keymap.set('n', 'q', toggle, { buffer = bufnr, desc = 'Close scratch buffer' })

  local height = scratch_height(bufnr)
  local winnr = 0

  if vim.api.nvim_buf_get_name(0) ~= '' then
    winnr = vim.api.nvim_open_win(bufnr, false, {
      split = 'above',
      win = 0,
      height = height,
    })
  else
    vim.api.nvim_set_current_buf(bufnr)
    winnr = previous_win
  end

  if previous_buf ~= bufnr then
    vim.api.nvim_win_set_var(winnr, 'workspace_scratch_prev', previous_buf)
  end

  if winnr ~= 0 then
    vim.api.nvim_set_current_win(winnr)
  end
end

M.toggle = toggle

function M.on_workspace_removed(root)
  root = vim.fs.normalize(root)
  for _, buf in ipairs(scratch_buffers()) do
    if vim.b[buf].workspace_scratch == root then
      save_scratch(buf)
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
  end
end

function M.setup()
  vim.keymap.set('n', '<leader>x', toggle, { desc = 'Toggle workspace scratch pad' })

  local group = vim.api.nvim_create_augroup('WorkspaceScratch', { clear = true })
  vim.api.nvim_create_autocmd({ 'ExitPre', 'VimLeavePre' }, {
    group = group,
    callback = function(args)
      for _, buf in ipairs(scratch_buffers()) do
        save_scratch(buf)
        if args.event == 'VimLeavePre' then
          pcall(vim.api.nvim_buf_delete, buf, { force = true })
        end
      end
    end,
  })
end

return M
