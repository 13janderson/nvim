-- One global row: open workspace slots on the left, active workspace name next
-- to them, and the active workspace's tabs right-aligned (first tab leftmost).
local registry = require 'custom.my.workspaces.registry'

local M = {}

local function escape(text)
  return (text:gsub('%%', '%%%%'))
end

local function tab_label(tab)
  local buf = vim.api.nvim_win_get_buf(vim.api.nvim_tabpage_get_win(tab))
  if vim.bo[buf].buftype == 'terminal' then
    return 'terminal'
  end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == '' then
    return '[No Name]'
  end
  return vim.fs.basename(name)
end

local function to_hex(value)
  if type(value) == 'number' then
    return string.format('#%06x', value)
  end
  return value
end

local function get_hl(name)
  local ok, group = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
  if not ok or not group then
    return {}
  end
  return group
end

local function make_hl(fg, bg, extra)
  local spec = {}
  if fg then
    spec.fg = fg
  end
  if bg then
    spec.bg = bg
  end
  if extra then
    spec = vim.tbl_extend('force', spec, extra)
  end
  return spec
end

local function define_highlights()
  local normal = get_hl('Normal')
  local tabline = get_hl('TabLine')
  local tabline_fill = get_hl('TabLineFill')
  local winbar = get_hl('WinBar')
  local special = get_hl('Special')
  local title = get_hl('Title')
  local nontext = get_hl('NonText')

  local panel_bg = to_hex(tabline_fill.bg) or to_hex(winbar.bg) or to_hex(normal.bg)
  local text_fg = to_hex(normal.fg) or to_hex(tabline.fg) or to_hex(title.fg)
  local subtle_fg = to_hex(tabline.fg) or to_hex(winbar.fg) or text_fg
  local muted_fg = to_hex(nontext.fg) or subtle_fg
  local accent_fg = to_hex(special.fg) or to_hex(title.fg) or text_fg
  -- Dark text on the accent block; falls back to the panel colour when the
  -- editor background is transparent.
  local on_accent_fg = to_hex(normal.bg) or panel_bg

  local set = vim.api.nvim_set_hl
  set(0, 'WorkspaceSlot', make_hl(muted_fg, panel_bg))
  set(0, 'WorkspaceSlotActive', make_hl(accent_fg, panel_bg, { bold = true }))
  set(0, 'WorkspaceName', make_hl(on_accent_fg, accent_fg, { bold = true }))
  set(0, 'WorkspaceArrow', make_hl(accent_fg, panel_bg))
end

function M.setup_highlights()
  local group = vim.api.nvim_create_augroup('workspaces_tabline', { clear = true })
  vim.api.nvim_create_autocmd('ColorScheme', {
    group = group,
    callback = define_highlights,
  })
  define_highlights()
end

function M.click(minwid, _clicks, button, _modifiers)
  if button ~= 'l' or not minwid or minwid <= 0 then
    return
  end
  vim.schedule(function()
    registry.switch(minwid)
  end)
end

_G.WorkspacesClick = M.click

local function workspace_slots()
  local parts = {}
  for _, n in ipairs(registry.slot_numbers()) do
    local hl = n == registry.active and 'WorkspaceSlotActive' or 'WorkspaceSlot'
    local body = string.format('%%#%s# %d ', hl, n)
    table.insert(parts, string.format('%%%d@v:lua.WorkspacesClick@%s%%X', n, body))
  end
  return table.concat(parts)
end

local function workspace_name()
  local ws = registry.active_slot()
  if not ws then
    return ''
  end
  return string.format(
    '%%#WorkspaceName# %s %%#WorkspaceArrow#\u{e0b0}%%#TabLineFill# ',
    escape(ws.name)
  )
end

local function workspace_tabs(ws)
  local current = vim.api.nvim_get_current_tabpage()
  local parts = {}
  for _, tab in ipairs(ws.tabs) do
    if vim.api.nvim_tabpage_is_valid(tab) then
      local hl = tab == current and '%#TabLineSel#' or '%#TabLine#'
      local tabnr = vim.api.nvim_tabpage_get_number(tab)
      table.insert(parts, string.format('%s%%%dT %s %%T', hl, tabnr, escape(tab_label(tab))))
    end
  end
  return table.concat(parts)
end

-- Tabline expression: workspace slots + active name on the left, tabs on the
-- right.
function M.render()
  local ws = registry.active_slot()
  local tabs = ws and workspace_tabs(ws) or ''
  return workspace_slots() .. workspace_name() .. '%=' .. tabs .. '%#TabLineFill#%T'
end

return M
