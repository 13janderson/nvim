local M = {}

local api = vim.api
local mc_ns = api.nvim_create_namespace 'nvim.multicursor'
local preview_ns = api.nvim_create_namespace 'custom.multicursor_picker.preview'

local function buffer_name(bufnr)
  local name = api.nvim_buf_get_name(bufnr)
  if name == '' then
    return '[No Name]'
  end
  return vim.fn.fnamemodify(name, ':~:.')
end

local function collect_cursors()
  local current_bufnr = api.nvim_get_current_buf()
  local current = {}
  local others = {}

  for _, bufnr in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_valid(bufnr) and api.nvim_buf_is_loaded(bufnr) then
      local marks = api.nvim_buf_get_extmarks(bufnr, mc_ns, 0, -1, { details = false })
      if #marks > 0 then
        local name = buffer_name(bufnr)
        for _, mark in ipairs(marks) do
          local id, row, col = mark[1], mark[2], mark[3]
          local line = api.nvim_buf_get_lines(bufnr, row, row + 1, false)[1] or ''
          local item = {
            bufnr = bufnr,
            id = id,
            lnum = row + 1,
            col = col + 1,
            name = name,
            line = line,
          }
          local list = bufnr == current_bufnr and current or others
          list[#list + 1] = item
        end
      end
    end
  end

  local function by_position(a, b)
    if a.lnum == b.lnum then
      return a.col < b.col
    end
    return a.lnum < b.lnum
  end
  table.sort(current, by_position)
  table.sort(others, by_position)

  local items = {}
  vim.list_extend(items, current)
  vim.list_extend(items, others)
  return items
end

local function make_entry_maker(items, opts)
  local entry_display = require 'telescope.pickers.entry_display'
  local make_entry = require 'telescope.make_entry'
  local utils = require 'telescope.utils'

  local disable_devicons = opts.disable_devicons
  local icon_width = 0
  if not disable_devicons then
    local icon = utils.get_devicons('fname', disable_devicons)
    icon_width = vim.fn.strdisplaywidth(icon)
  end

  local name_width = 0
  local coord_width = 0
  for _, item in ipairs(items) do
    name_width = math.max(name_width, vim.fn.strdisplaywidth(item.name))
    coord_width = math.max(coord_width, #string.format('%d:%d', item.lnum, item.col))
  end
  name_width = math.min(name_width, 40)
  coord_width = math.max(coord_width, 5)

  local display_items = {}
  if icon_width > 0 then
    table.insert(display_items, { width = icon_width })
  end
  table.insert(display_items, { width = name_width })
  table.insert(display_items, { width = coord_width, right_justify = true })
  table.insert(display_items, { remaining = true })

  local displayer = entry_display.create {
    separator = ' ',
    items = display_items,
  }

  local function make_display(entry)
    local row = {}
    if icon_width > 0 then
      table.insert(row, { entry.icon, entry.icon_hl })
    end
    table.insert(row, { entry.name, 'TelescopeResultsIdentifier' })
    table.insert(row, { entry.coordinates, 'TelescopeResultsLineNr' })
    table.insert(row, entry.text)
    return displayer(row)
  end

  return function(item)
    local icon, icon_hl = '', nil
    if not disable_devicons then
      icon, icon_hl = utils.get_devicons(item.name, disable_devicons)
      icon = icon or ''
    end

    return make_entry.set_default_entry_mt({
      value = item,
      ordinal = string.format('%s %d %d %s', item.name, item.lnum, item.col, item.line),
      display = make_display,
      bufnr = item.bufnr,
      filename = item.name,
      lnum = item.lnum,
      col = item.col,
      name = item.name,
      icon = icon,
      icon_hl = icon_hl,
      coordinates = string.format('%d:%d', item.lnum, item.col),
      text = item.line,
      extmark_id = item.id,
    }, {})
  end
end

local function make_previewer()
  local previewers = require 'telescope.previewers'

  return previewers.new_buffer_previewer {
    title = 'Multicursor',
    dyn_title = function(_, entry)
      local prefix = entry.icon ~= '' and (entry.icon .. ' ') or ''
      return string.format('%s%s:%d:%d', prefix, entry.name, entry.lnum, entry.col)
    end,
    get_buffer_by_name = function(_, entry)
      return 'multicursor://' .. tostring(entry.bufnr)
    end,
    define_preview = function(self, entry)
      local bufnr = entry.bufnr
      if not api.nvim_buf_is_valid(bufnr) or not api.nvim_buf_is_loaded(bufnr) then
        return
      end

      local pbufnr = self.state.bufnr
      local lines = api.nvim_buf_get_lines(bufnr, 0, -1, false)
      api.nvim_buf_set_lines(pbufnr, 0, -1, false, lines)

      local ft = vim.bo[bufnr].filetype
      if vim.bo[pbufnr].filetype ~= ft then
        vim.bo[pbufnr].filetype = ft
      end

      api.nvim_buf_clear_namespace(pbufnr, preview_ns, 0, -1)
      local row = entry.lnum - 1
      local line = lines[row + 1] or ''
      local col = math.max(0, entry.col - 1)
      api.nvim_buf_set_extmark(pbufnr, preview_ns, row, 0, {
        end_row = row + 1,
        hl_group = 'TelescopePreviewLine',
        hl_eol = true,
      })
      if col < #line then
        api.nvim_buf_set_extmark(pbufnr, preview_ns, row, col, {
          end_col = col + 1,
          hl_group = 'TelescopePreviewMatch',
        })
      end

      local winid = self.state.winid
      local cursor = { entry.lnum, col }
      vim.schedule(function()
        if api.nvim_win_is_valid(winid) and api.nvim_win_get_buf(winid) == pbufnr then
          pcall(api.nvim_win_set_cursor, winid, cursor)
          api.nvim_win_call(winid, function()
            vim.cmd 'normal! zz'
          end)
        end
      end)
    end,
  }
end

local function select_cursor(prompt_bufnr)
  local action_state = require 'telescope.actions.state'
  local actions = require 'telescope.actions'
  local entry = action_state.get_selected_entry()
  if not entry then
    return
  end

  local bufnr, lnum, col = entry.bufnr, entry.lnum, entry.col
  actions.close(prompt_bufnr)

  if not api.nvim_buf_is_valid(bufnr) or not api.nvim_buf_is_loaded(bufnr) then
    vim.notify('Multicursor buffer is no longer loaded', vim.log.levels.WARN)
    return
  end

  vim.cmd "normal! m'"

  local target_win
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if api.nvim_win_get_buf(win) == bufnr then
      target_win = win
      break
    end
  end

  if target_win then
    if target_win ~= api.nvim_get_current_win() then
      api.nvim_set_current_win(target_win)
    end
  else
    target_win = api.nvim_get_current_win()
    api.nvim_win_set_buf(target_win, bufnr)
  end

  pcall(api.nvim_win_set_cursor, target_win, { lnum, col - 1 })
end

local function delete_cursor(prompt_bufnr)
  local action_state = require 'telescope.actions.state'
  local picker = action_state.get_current_picker(prompt_bufnr)
  picker:delete_selection(function(entry)
    if api.nvim_buf_is_valid(entry.bufnr) and api.nvim_buf_is_loaded(entry.bufnr) then
      pcall(api.nvim_buf_del_extmark, entry.bufnr, mc_ns, entry.extmark_id)
    end
    return true
  end)
end

function M.pick(opts)
  opts = opts or {}
  local items = collect_cursors()
  if #items == 0 then
    vim.notify('No multicursors in loaded buffers', vim.log.levels.INFO)
    return
  end

  local pickers = require 'telescope.pickers'
  local finders = require 'telescope.finders'
  local conf = require('telescope.config').values

  pickers
    .new(opts, {
      prompt_title = 'Multicursors',
      finder = finders.new_table {
        results = items,
        entry_maker = make_entry_maker(items, opts),
      },
      previewer = make_previewer(),
      sorter = conf.generic_sorter(opts),
      attach_mappings = function(_, map)
        local function both(lhs, action)
          map('i', lhs, action)
          map('n', lhs, action)
        end
        both('<CR>', select_cursor)
        both('<C-d>', delete_cursor)
        return true
      end,
    })
    :find()
end

return M
