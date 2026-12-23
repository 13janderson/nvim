-- Workspace state. Each slot (1-10) holds one project root and the tabpages
-- that belong to it. Native tabpages still exist globally; this module only
-- decides which of them a workspace owns.
local M = {}

local MAX_SLOTS = 10

M.slots = {}
M.active = nil
M.previous = nil
M.pending_focus = nil
M.remove_callbacks = {}
M.clock = 0

local function valid(tab)
  return tab ~= nil and vim.api.nvim_tabpage_is_valid(tab)
end

local function mark_used(ws)
  M.clock = M.clock + 1
  ws.last_used = M.clock
end

-- Move `tab` to the front of the workspace's most-recently-used list.
local function touch(ws, tab)
  for i = #ws.recent, 1, -1 do
    if ws.recent[i] == tab then
      table.remove(ws.recent, i)
    end
  end
  table.insert(ws.recent, 1, tab)
end

function M.normalize(path)
  local full = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(path), ':p'))
  return (full:gsub('/+$', ''))
end

function M.slot_numbers()
  local nums = vim.tbl_keys(M.slots)
  table.sort(nums)
  return nums
end

function M.count()
  return #M.slot_numbers()
end

function M.first_free()
  for n = 1, MAX_SLOTS do
    if not M.slots[n] then
      return n
    end
  end
end

function M.active_slot()
  return M.active and M.slots[M.active] or nil
end

-- Directory that per-workspace things (toggled terminals, LSP) are keyed by.
function M.scope_root()
  local ws = M.active_slot()
  return ws and ws.root or vim.fn.getcwd()
end

function M.find_root(root)
  for n, ws in pairs(M.slots) do
    if ws.root == root then
      return n
    end
  end
end

function M.slot_of_tab(tab)
  for n, ws in pairs(M.slots) do
    if vim.tbl_contains(ws.tabs, tab) then
      return n
    end
  end
end

-- Slot whose root is the longest prefix of `path`, if any.
function M.containing(path)
  local best, best_len
  for n, ws in pairs(M.slots) do
    if path == ws.root or vim.startswith(path, ws.root .. '/') then
      if not best or #ws.root > best_len then
        best, best_len = n, #ws.root
      end
    end
  end
  return best
end

function M.roots()
  local roots = {}
  for _, ws in pairs(M.slots) do
    table.insert(roots, ws.root)
  end
  return roots
end

function M.on_remove(callback)
  table.insert(M.remove_callbacks, callback)
end

function M.untrack(tab)
  for _, ws in pairs(M.slots) do
    for i = #ws.tabs, 1, -1 do
      if ws.tabs[i] == tab then
        table.remove(ws.tabs, i)
      end
    end
    for i = #ws.recent, 1, -1 do
      if ws.recent[i] == tab then
        table.remove(ws.recent, i)
      end
    end
  end
end

function M.track(n, tab)
  M.untrack(tab)
  local ws = M.slots[n]
  table.insert(ws.tabs, tab)
  touch(ws, tab)
end

-- Drop closed tabs. A workspace with no tabs left is removed.
function M.prune()
  local removed = false
  for n, ws in pairs(M.slots) do
    local live = {}
    for _, tab in ipairs(ws.tabs) do
      if valid(tab) then
        table.insert(live, tab)
      end
    end
    ws.tabs = live
    ws.recent = vim.tbl_filter(valid, ws.recent)
    if #live == 0 then
      removed = true
      M.slots[n] = nil
      if M.previous == n then
        M.previous = nil
      end
      if M.active == n then
        M.active = nil
      end
      for _, callback in ipairs(M.remove_callbacks) do
        callback(ws.root, M.roots())
      end
    end
  end
  if removed then
    vim.cmd.redrawtabline()
  end
end

function M.switch(n)
  local ws = M.slots[n]
  if not ws then
    return false
  end
  if M.active and M.active ~= n then
    M.previous = M.active
  end
  M.active = n
  mark_used(ws)
  local target = ws.recent[1]
  if not valid(target) then
    target = ws.tabs[1]
  end
  if valid(target) then
    vim.api.nvim_set_current_tabpage(target)
  end
  return true
end

-- Move to the next (delta > 0) or previous workspace by slot number, wrapping.
function M.step(delta)
  local nums = M.slot_numbers()
  if #nums == 0 then
    return
  end
  local idx
  for i, n in ipairs(nums) do
    if n == M.active then
      idx = i
    end
  end
  local target
  if idx then
    target = nums[(idx - 1 + delta) % #nums + 1]
  else
    target = delta > 0 and nums[1] or nums[#nums]
  end
  M.switch(target)
end

function M.last()
  if M.previous and M.slots[M.previous] then
    M.switch(M.previous)
  end
end

function M.is_blank_tab(tab)
  if #vim.api.nvim_tabpage_list_wins(tab) ~= 1 then
    return false
  end
  local buf = vim.api.nvim_win_get_buf(vim.api.nvim_tabpage_get_win(tab))
  return vim.api.nvim_buf_get_name(buf) == ''
    and vim.bo[buf].buftype == ''
    and not vim.bo[buf].modified
    and vim.api.nvim_buf_line_count(buf) == 1
    and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ''
end

-- Create a workspace for `root` in `slot` (or the first free slot). The
-- current tab is reused when it's a blank, untracked tab, which is what a
-- fresh server starts with.
function M.open(root, slot)
  root = M.normalize(root)
  if vim.fn.isdirectory(root) == 0 then
    vim.notify('Not a directory: ' .. root, vim.log.levels.WARN)
    return nil
  end

  slot = slot or M.first_free()
  if not slot then
    vim.notify('All ' .. MAX_SLOTS .. ' workspaces are in use', vim.log.levels.WARN)
    return nil
  end
  if M.slots[slot] then
    vim.notify('Workspace ' .. slot .. ' is already in use', vim.log.levels.WARN)
    return nil
  end

  local cur = vim.api.nvim_get_current_tabpage()
  if M.slot_of_tab(cur) or not M.is_blank_tab(cur) then
    vim.cmd.tabnew()
  end
  local tab = vim.api.nvim_get_current_tabpage()
  M.untrack(tab)
  vim.cmd.tcd(vim.fn.fnameescape(root))

  M.slots[slot] = {
    root = root,
    name = vim.fs.basename(root),
    tabs = { tab },
    recent = { tab },
  }
  mark_used(M.slots[slot])
  if M.active and M.active ~= slot then
    M.previous = M.active
  end
  M.active = slot
  return slot
end

function M.open_or_switch(root, slot)
  local existing = M.find_root(M.normalize(root))
  if existing then
    M.switch(existing)
    return existing
  end
  return M.open(root, slot)
end

function M.new_tab()
  vim.cmd.tabnew()
  vim.cmd.terminal()
  vim.cmd.startinsert()
end

function M.close_tab()
  if #vim.api.nvim_list_tabpages() <= 1 then
    vim.notify('This is the last tab', vim.log.levels.INFO)
    return
  end
  vim.cmd.tabclose()
end

-- gt/gT within the active workspace. A count jumps to that tab of the
-- workspace. Returns false when there's no workspace, so the caller can fall
-- back to native tab navigation.
function M.go_to_tab(n)
  local ws = M.active_slot()
  if not ws then
    return false
  end
  if ws.tabs[n] then
    vim.api.nvim_set_current_tabpage(ws.tabs[n])
  end
  return true
end

-- Close every other tab in the active workspace.
function M.close_others()
  local ws = M.active_slot()
  if not ws then
    return
  end
  local keep = vim.api.nvim_get_current_tabpage()
  for _, tab in ipairs(vim.deepcopy(ws.tabs)) do
    if tab ~= keep and valid(tab) then
      vim.api.nvim_set_current_tabpage(tab)
      vim.cmd.tabclose()
    end
  end
  if valid(keep) then
    vim.api.nvim_set_current_tabpage(keep)
  end
end

function M.step_tab(count, delta)
  local ws = M.active_slot()
  if not ws or #ws.tabs == 0 then
    return false
  end
  local cur = vim.api.nvim_get_current_tabpage()
  local idx = 1
  for i, tab in ipairs(ws.tabs) do
    if tab == cur then
      idx = i
    end
  end
  local target
  if count > 0 then
    target = math.min(count, #ws.tabs)
  else
    target = (idx - 1 + delta) % #ws.tabs + 1
  end
  vim.api.nvim_set_current_tabpage(ws.tabs[target])
  return true
end

local function index_in(list, tab)
  for i, item in ipairs(list) do
    if item == tab then
      return i
    end
  end
end

-- Target index in the workspace strip for a :tabmove argument, using the same
-- rules as native tabmove: '', '$', 'N' (after tab N, counted before the move),
-- '+N' and '-N', '.' (no-op) and '#' (the tab visited before this one).
local function tab_target(spec, ws, cur, i)
  if spec == '.' then
    return i
  end
  spec = spec:gsub('^%.', '')
  local count = #ws.tabs
  if spec == '' or spec == '$' then
    return count
  end
  if spec == '#' then
    local other
    for _, tab in ipairs(ws.recent) do
      other = tab ~= cur and index_in(ws.tabs, tab)
      if other then
        break
      end
    end
    if not other then
      return nil
    end
    spec = tostring(other)
  end
  local sign, digits = spec:match '^([+-])(%d*)$'
  if sign then
    local step = digits == '' and 1 or tonumber(digits)
    local t = sign == '+' and i + step or i - step
    if t < 1 or t > count then
      return nil
    end
    return t
  end
  local n = tonumber(spec)
  if not n or n > count then
    return nil
  end
  return n < i and n + 1 or n
end

-- :tabmove within the workspace owning the current tab. `spec` is the argument
-- as typed. Native tabpages are moved too, anchored on the neighbouring
-- workspace tabs, so tabs from other workspaces keep their places.
function M.move_tab(spec)
  local cur = vim.api.nvim_get_current_tabpage()
  local n = M.slot_of_tab(cur)
  if not n then
    return false
  end
  local ws = M.slots[n]
  local i = index_in(ws.tabs, cur)
  local t = tab_target(spec, ws, cur, i)
  if not t then
    vim.notify(('E475: Invalid argument: %s'):format(spec), vim.log.levels.ERROR)
    return true
  end
  if t == i then
    return true
  end
  local number = vim.api.nvim_tabpage_get_number
  if t > i then
    vim.cmd(number(ws.tabs[t]) .. 'tabmove')
  else
    vim.cmd((number(ws.tabs[t]) - 1) .. 'tabmove')
  end
  table.remove(ws.tabs, i)
  table.insert(ws.tabs, t, cur)
  vim.cmd.redrawtabline()
  return true
end

-- Called over RPC by bin/nvim-ws. Each file opens in the workspace containing
-- it. Files outside every workspace go to the workspace containing `cwd`,
-- which is opened if needed.
function M.open_files(paths, cwd)
  local fallback = M.containing(M.normalize(cwd)) or M.open(cwd)
  for _, path in ipairs(paths) do
    local full = M.normalize(path)
    local n = M.containing(full) or fallback
    if n then
      M.switch(n)
    end
    if M.is_blank_tab(vim.api.nvim_get_current_tabpage()) then
      vim.cmd.edit(vim.fn.fnameescape(full))
    else
      vim.cmd.tabedit(vim.fn.fnameescape(full))
    end
  end
end

function M.setup_autocmds()
  local group = vim.api.nvim_create_augroup('workspaces', { clear = true })

  -- New tabs join the active workspace and start in its root.
  vim.api.nvim_create_autocmd('TabNew', {
    group = group,
    callback = function()
      local cur = vim.api.nvim_get_current_tabpage()
      local ws = M.active_slot()
      if ws and not M.slot_of_tab(cur) then
        M.track(M.active, cur)
        vim.cmd.tcd(vim.fn.fnameescape(ws.root))
      end
    end,
  })

  -- Following a tab into another workspace (gt, :tabnext, mouse) makes that
  -- workspace active. Untracked tabs join the active workspace.
  vim.api.nvim_create_autocmd('TabEnter', {
    group = group,
    callback = function()
      local cur = vim.api.nvim_get_current_tabpage()
      local n = M.slot_of_tab(cur)
      if n then
        if M.active and M.active ~= n then
          M.previous = M.active
        end
        M.active = n
        touch(M.slots[n], cur)
        mark_used(M.slots[n])
      elseif M.active_slot() then
        M.track(M.active, cur)
      end
    end,
  })

  -- Remember which sibling tab to show when the current one closes.
  vim.api.nvim_create_autocmd('TabClosedPre', {
    group = group,
    callback = function()
      M.pending_focus = nil
      local cur = vim.api.nvim_get_current_tabpage()
      local n = M.slot_of_tab(cur)
      local ws = n and M.slots[n]
      if ws and #ws.tabs > 1 then
        for _, tab in ipairs(ws.recent) do
          if tab ~= cur and vim.tbl_contains(ws.tabs, tab) then
            M.pending_focus = tab
            break
          end
        end
      end
    end,
  })

  vim.api.nvim_create_autocmd('TabClosed', {
    group = group,
    callback = function()
      local target = M.pending_focus
      M.pending_focus = nil
      vim.schedule(function()
        M.prune()
        if valid(target) then
          vim.api.nvim_set_current_tabpage(target)
        elseif not M.active_slot() then
          local fallback = M.previous and M.slots[M.previous] and M.previous or M.slot_numbers()[1]
          if fallback then
            M.switch(fallback)
          end
        end
      end)
    end,
  })
end

return M
