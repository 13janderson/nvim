-- Togglable terminals, one per workspace. Toggling shows the terminal in a
-- split (or a new tab), toggling again hides it, and the cursor goes back to
-- the window it was opened from. Only one toggled terminal is visible at a
-- time, across all toggles and workspaces.
local registry = require 'custom.my.workspaces.registry'

local M = {}

-- Text window each workspace returns to. Shared by every toggle.
local anchors = {}

local Toggle = {}
Toggle.__index = Toggle

-- opts.cmd            command to run (nil or '' for the default shell)
-- opts.force_vsplit   always open in a vertical split
-- opts.new_tab        always open in a new tab
-- opts.buffer_keymaps { [mode] = { { lhs, rhs, opts }, ... } } for the terminal buffer
-- opts.precheck       function returning false to abort the toggle
function M.new(opts)
  return setmetatable({
    by_scope = {},
    cmd = opts.cmd,
    force_vsplit = opts.force_vsplit or false,
    new_tab = opts.new_tab or false,
    buffer_keymaps = opts.buffer_keymaps or {},
    precheck = opts.precheck,
    sibling = nil,
  }, Toggle)
end

local function buf_valid(b)
  return b and b > 0 and vim.api.nvim_buf_is_valid(b)
end

local function anchor_valid(scope)
  local a = anchors[scope]
  return a and a.winid and a.winid > 0 and vim.api.nvim_win_is_valid(a.winid)
end

local function is_empty_buffer(buf)
  local lines = vim.api.nvim_buf_get_lines(buf or 0, 0, -1, false)
  return #lines == 1 and lines[1] == ''
end

-- Close the window, unless it's the last one in the window layout, where it's hidden instead.
local function close_or_hide()
  if vim.fn.winnr '$' == 1 and vim.fn.tabpagenr '$' > 1 then
    vim.cmd 'close'
  else
    vim.cmd 'hide'
  end
end

local function hide_windows_of(bufnr)
  local prev_win = vim.api.nvim_get_current_win()
  for _, winid in ipairs(vim.fn.win_findbuf(bufnr)) do
    if pcall(vim.api.nvim_set_current_win, winid) then
      close_or_hide()
    end
  end
  pcall(vim.api.nvim_set_current_win, prev_win)
end

local function hide_other_terminals(keep_buf, dict)
  for _, info in pairs(dict) do
    if buf_valid(info.bufnr) and info.bufnr ~= keep_buf then
      hide_windows_of(info.bufnr)
    end
  end
end

local function visible_in_current_tab(dict)
  local current_tab = vim.fn.tabpagenr()
  for _, info in pairs(dict) do
    if buf_valid(info.bufnr) then
      for _, winid in ipairs(vim.fn.win_findbuf(info.bufnr)) do
        local wininfo = vim.fn.win_id2tabwin(winid)
        if #wininfo >= 2 and wininfo[1] == current_tab then
          return true
        end
      end
    end
  end
  return false
end

local function split_cmd(cnt, other_visible)
  if cnt == 0 and other_visible then
    return 'vsplit'
  elseif cnt == 0 then
    return 'split'
  else
    return cnt .. 'split'
  end
end

-- Return to the window (and tab) the terminal was opened from.
local function goto_previous_context(info)
  local target_tab = info.prevtab
  local target_buf = info.prevbuf
  local target_winnr = 0

  if target_tab and target_tab > 0 and target_tab <= vim.fn.tabpagenr '$' then
    if buf_valid(target_buf) then
      local winid = vim.fn.bufwinid(target_buf)
      if winid > 0 then
        local wininfo = vim.fn.win_id2tabwin(winid)
        if #wininfo >= 2 and wininfo[1] == target_tab then
          target_winnr = wininfo[2]
        end
      end
    end

    if target_winnr == 0 then
      local prevwid = info.prevwid
      if prevwid and prevwid > 0 then
        local prev_tabwin = vim.fn.win_id2tabwin(prevwid)
        if #prev_tabwin >= 2 and prev_tabwin[1] == target_tab and prev_tabwin[2] > 0 then
          target_winnr = prev_tabwin[2]
        end
      end
    end

    vim.cmd('tabnext ' .. target_tab)
    if target_winnr > 0 then
      vim.cmd(target_winnr .. 'wincmd w')
    elseif buf_valid(target_buf) then
      vim.api.nvim_set_current_buf(target_buf)
    else
      vim.cmd 'wincmd p'
    end
  else
    local prevwid = info.prevwid
    if prevwid and prevwid > 0 then
      local ok = pcall(vim.api.nvim_set_current_win, prevwid)
      if not ok then
        vim.cmd 'wincmd p'
      end
    else
      vim.cmd 'wincmd p'
    end
  end
end

function Toggle:visible_in_current_tab()
  return visible_in_current_tab(self.by_scope)
end

function Toggle:toggle(cnt, here)
  if self.precheck and not self.precheck() then
    return
  end
  local other_visible = self.sibling ~= nil and self.sibling:visible_in_current_tab() or false
  self:_toggle(cnt, here, other_visible)
end

function Toggle:_toggle(cnt, here, other_visible)
  local scope = registry.scope_root()
  local dict = self.by_scope

  -- In one of this toggle's terminals: go back to where it was opened from.
  if vim.bo.buftype == 'terminal' then
    local curbuf = vim.api.nvim_get_current_buf()
    for _, info in pairs(dict) do
      if info.bufnr == curbuf then
        if self.new_tab and vim.fn.winnr '$' == 1 and vim.fn.tabpagenr '$' > 1 then
          vim.cmd 'tabclose'
        end
        goto_previous_context(info)
        return
      end
    end
  end

  if not dict[scope] then
    dict[scope] = {
      bufnr = -1,
      prevwid = vim.api.nvim_get_current_win(),
      prevtab = vim.api.nvim_get_current_tabpage(),
      prevbuf = vim.api.nvim_get_current_buf(),
    }
  end

  local info = dict[scope]
  local b = info.bufnr
  if not buf_valid(b) then
    b = -1
    info.bufnr = -1
  end

  -- Bring the terminal into a split in the current tab.
  if b > 0 and here then
    local prev_win = vim.api.nvim_get_current_win()
    local prev_tab = vim.api.nvim_get_current_tabpage()
    local prev_buf = vim.api.nvim_get_current_buf()
    local was_terminal = vim.bo.buftype == 'terminal'

    hide_other_terminals(b, dict)
    hide_windows_of(b)

    if not was_terminal and not anchor_valid(scope) then
      anchors[scope] = { winid = prev_win, tabpage = prev_tab, bufnr = prev_buf }
    end

    vim.cmd(self.force_vsplit and 'rightbelow vsplit' or split_cmd(cnt, other_visible))
    vim.api.nvim_set_current_buf(b)
    vim.bo.buflisted = false

    if anchor_valid(scope) then
      local a = anchors[scope]
      info.prevwid, info.prevtab, info.prevbuf = a.winid, a.tabpage, a.bufnr
    else
      info.prevwid, info.prevtab, info.prevbuf = prev_win, prev_tab, prev_buf
    end
    return
  end

  -- Record where the user was before switching to the terminal.
  local curbuf = vim.api.nvim_get_current_buf()
  local curtab = vim.api.nvim_get_current_tabpage()
  local curwinid = vim.api.nvim_get_current_win()

  if vim.bo.buftype == 'terminal' then
    if anchor_valid(scope) then
      local a = anchors[scope]
      curwinid, curtab, curbuf = a.winid, a.tabpage, a.bufnr
    end
  elseif not anchor_valid(scope) then
    anchors[scope] = { winid = curwinid, tabpage = curtab, bufnr = curbuf }
  end

  hide_other_terminals(b, dict)

  if cnt == 0 and b > 0 and vim.fn.winbufnr(info.prevwid) == b then
    vim.api.nvim_set_current_win(info.prevwid)
  elseif b > 0 then
    local w = vim.fn.bufwinid(b)
    if cnt == 0 and w > 0 then
      vim.api.nvim_set_current_win(w)
    else
      local wins = vim.fn.win_findbuf(b)
      if cnt == 0 and not vim.tbl_isempty(wins) then
        local target_tab = vim.fn.win_id2tabwin(wins[1])[1]
        if target_tab and target_tab > 0 then
          vim.cmd('tabnext ' .. target_tab)
        end
        vim.api.nvim_set_current_win(wins[1])
      else
        if self.new_tab then
          vim.cmd 'tabnew'
        else
          vim.cmd(self.force_vsplit and 'rightbelow vsplit' or split_cmd(cnt, other_visible))
        end
        vim.api.nvim_set_current_buf(b)
      end
    end

    -- Opening the terminal in an empty buffer: discard that buffer and retry.
    if vim.bo.buftype ~= 'terminal' and is_empty_buffer(0) then
      pcall(vim.api.nvim_set_current_win, info.prevwid)
      vim.api.nvim_buf_delete(b, { force = true })
      info.bufnr = -1
      return self:_toggle(cnt, here, other_visible)
    end
  else
    if self.new_tab then
      vim.cmd 'tabnew'
    elseif not here then
      vim.cmd(self.force_vsplit and 'rightbelow vsplit' or split_cmd(cnt, other_visible))
    end

    if self.cmd and self.cmd ~= '' then
      vim.cmd('terminal ' .. self.cmd)
    else
      vim.cmd 'terminal'
    end

    local new_buf = vim.api.nvim_get_current_buf()
    vim.bo.scrollback = -1
    info.bufnr = new_buf

    for mode, mappings in pairs(self.buffer_keymaps) do
      for _, m in ipairs(mappings) do
        local opts = vim.deepcopy(m[3] or {})
        opts.buffer = new_buf
        vim.keymap.set(mode, m[1], m[2], opts)
      end
    end
  end

  info.prevwid = curwinid
  info.prevtab = curtab
  info.prevbuf = curbuf
  vim.bo.buflisted = false
end

-- Wipe this toggle's terminal buffers. Used on :qa! and VimLeavePre.
function Toggle:wipe_all()
  for _, info in pairs(self.by_scope) do
    if buf_valid(info.bufnr) then
      pcall(vim.api.nvim_buf_delete, info.bufnr, { force = true })
    end
    info.bufnr = -1
  end
end

return M
