local M = {}

local weekly = require 'custom.my.weekly'

local committing = false

local function buffer_valid(buf)
  return buf and buf > 0 and vim.api.nvim_buf_is_valid(buf)
end

local function find_capture_buffer()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if buffer_valid(buf) and vim.b[buf].daily_capture then
      return buf
    end
  end
end

local function close_buffer(buf)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    pcall(vim.api.nvim_win_close, win, true)
  end
  if buffer_valid(buf) then
    pcall(vim.api.nvim_buf_delete, buf, { force = true })
  end
end


local function set_capture_identity(buf, target)
  local label = target
  local name = 'capture://' .. label
  if vim.api.nvim_buf_get_name(buf) ~= name then
    pcall(vim.api.nvim_buf_set_name, buf, name)
  end
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if vim.api.nvim_win_get_config(win).relative ~= '' then
      pcall(vim.api.nvim_win_set_config, win, {
        title = label,
        title_pos = 'left',
      })
    end
  end
  return label
end

local function reload_if_open(path)
  local target = vim.fn.fnamemodify(path, ':p')
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if buffer_valid(buf) then
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= '' and vim.fn.fnamemodify(name, ':p') == target then
        vim.api.nvim_buf_call(buf, function()
          vim.cmd 'silent! checktime'
        end)
      end
    end
  end
end

local function find_buffer_for_path(path)
  local target = vim.fn.fnamemodify(path, ':p')
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if buffer_valid(buf) and vim.api.nvim_buf_is_loaded(buf) then
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= '' and vim.fn.fnamemodify(name, ':p') == target then
        return buf
      end
    end
  end
end

local function append_to_weekly(lines)
  local obsidian = require 'obsidian'
  local client = obsidian.get_client()
  local path = weekly.ensure(client)
  local buf = find_buffer_for_path(path)

  if buf then
    local was_modified = vim.bo[buf].modified
    local current = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, weekly.append_captures(current, lines))
    if was_modified then
      vim.notify('Captured into the open weekly note; save it to persist.', vim.log.levels.WARN)
    else
      vim.api.nvim_buf_call(buf, function()
        vim.cmd 'silent write'
      end)
    end
  else
    local current = vim.fn.readfile(path)
    local result = vim.fn.writefile(weekly.append_captures(current, lines), path)
    if result ~= 0 then
      error(string.format('failed to write %s', path))
    end
  end

  return path
end

local function note_path(dir, title)
  local obsidian = require 'obsidian'
  local client = obsidian.get_client()
  return vim.fs.joinpath(tostring(client:vault_root()), dir, title .. '.md')
end

local function timestamp_title(dir)
  local base = os.date '%Y-%m-%d-%H%M%S'
  local title = base
  local suffix = 1
  while vim.fn.filereadable(note_path(dir, title)) == 1 do
    suffix = suffix + 1
    title = base .. '-' .. suffix
  end
  return title
end

local function save_note(dir, title, lines)
  local obsidian = require 'obsidian'
  local client = obsidian.get_client()

  local note = client:create_note {
    title = title,
    id = title,
    dir = dir,
    no_write = true,
  }

  client:write_note(note, {
    update_content = function(content)
      vim.list_extend(content, { '' })
      vim.list_extend(content, lines)
      return content
    end,
  })

  local path = tostring(note.path)
  reload_if_open(path)
  return path
end

--- Prompt for a note title. Returns nil when the user cancels, unless the
--- buffer is already being unloaded, in which case fall back to a timestamp
--- so the capture is not lost.
local function prompt_title(dir, closing)
  local ok, input = pcall(vim.fn.input, dir .. '/')
  local title
  if ok then
    input = vim.trim(input or ''):gsub('%.md$', '')
    title = vim.fs.basename(input)
  end

  if not title or title == '' or title == '.' or title == '..' then
    if closing then
      title = timestamp_title(dir)
      vim.notify(
        string.format('No title given; saved capture as %s/%s', dir, title),
        vim.log.levels.WARN
      )
      return title
    end
    return nil
  end

  if vim.fn.filereadable(note_path(dir, title)) == 1 then
    vim.notify(string.format('Note already exists: %s/%s', dir, title), vim.log.levels.WARN)
    if closing then
      title = timestamp_title(dir)
      vim.notify(
        string.format('Saved capture as %s/%s instead', dir, title),
        vim.log.levels.WARN
      )
      return title
    end
    return nil
  end

  return title
end

local function commit(buf, closing)
  if not buffer_valid(buf) or committing or vim.b[buf].daily_capture_saved then
    return
  end

  committing = true

  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  while #lines > 0 and lines[#lines]:match '^%s*$' do
    table.remove(lines)
  end
  while #lines > 0 and lines[1]:match '^%s*$' do
    table.remove(lines, 1)
  end

  if #lines == 0 then
    vim.b[buf].daily_capture_saved = true
    committing = false
    if not closing then
      close_buffer(buf)
    end
    return
  end

  local target = vim.b[buf].daily_capture_target or 'weekly'
  local ok, result
  if target == 'weekly' then
    ok, result = pcall(append_to_weekly, lines)
  else
    local title = prompt_title(target, closing)
    if not title then
      committing = false
      return
    end
    ok, result = pcall(save_note, target, title, lines)
  end
  committing = false
  if not ok then
    vim.notify(string.format('Capture failed: %s', result), vim.log.levels.ERROR)
    return
  end

  vim.b[buf].daily_capture_saved = true
  vim.notify(string.format('Captured to %s', vim.fn.fnamemodify(result, ':~')), vim.log.levels.INFO)
  if not closing then
    close_buffer(buf)
  end
end

local function capture_label(target)
  if target == 'weekly' then
    return 'weekly/' .. weekly.title()
  end
  return target
end

function M.open(target, tiled)
  target = target or 'weekly'
  local label = capture_label(target)

  local existing = find_capture_buffer()
  if existing then
    vim.b[existing].daily_capture_target = target
    set_capture_identity(existing, label)
    local wins = vim.fn.win_findbuf(existing)
    if #wins > 0 then
      vim.api.nvim_set_current_win(wins[1])
    else
      vim.api.nvim_set_current_buf(existing)
    end
    return
  end

  local buf = vim.api.nvim_create_buf(false, true)
  vim.b[buf].daily_capture = true
  vim.b[buf].daily_capture_target = target
  set_capture_identity(buf, label)
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.bo[buf].buflisted = false
  vim.bo[buf].filetype = 'markdown'

  local width = math.min(90, math.max(40, math.floor(vim.o.columns * 0.7)))
  local height = math.min(20, math.max(8, math.floor(vim.o.lines * 0.35)))
  local row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1)
  local col = math.max(0, math.floor((vim.o.columns - width) / 2))

  local win
  if tiled then
    vim.cmd 'aboveleft split'
    win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(win, buf)
    vim.api.nvim_win_set_height(win, height)
  else
    win = vim.api.nvim_open_win(buf, true, {
      relative = 'editor',
      width = width,
      height = height,
      row = row,
      col = col,
      style = 'minimal',
      border = 'single',
      title = label,
      title_pos = 'left',
    })
  end

  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].signcolumn = 'no'
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].spell = false

  vim.keymap.set('n', 'q', function()
    commit(buf, false)
  end, { buffer = buf, desc = 'Save capture and close' })

  vim.keymap.set({ 'n', 'i' }, '<CR>', function()
    commit(buf, false)
  end, { buffer = buf, desc = 'Save capture and close' })

  vim.api.nvim_create_autocmd('BufUnload', {
    buffer = buf,
    once = true,
    callback = function()
      commit(buf, true)
    end,
  })
end

vim.keymap.set('n', 't<C-n>', function()
  M.open('weekly', true)
end, { desc = 'Capture to weekly thoughts (tiled)' })

vim.keymap.set('n', '1<C-n>', function()
  M.open '1_source_material'
end, { desc = 'Capture to source material' })

vim.keymap.set('n', '2<C-n>', function()
  M.open '2_ideas'
end, { desc = 'Capture to ideas' })

vim.keymap.set('n', '1t<C-n>', function()
  M.open('1_source_material', true)
end, { desc = 'Capture to source material (tiled)' })

vim.keymap.set('n', '2t<C-n>', function()
  M.open('2_ideas', true)
end, { desc = 'Capture to ideas (tiled)' })

vim.api.nvim_create_user_command('Capture', function()
  M.open 'weekly'
end, { desc = "Capture to this week's Thoughts" })

return M
