local M = {}

M.dir = 'weekly'
M.template = 'weekly'

local function monday(week_offset)
  week_offset = week_offset or 0
  local date = os.date '*t'
  local offset_to_monday = (date.wday == 1) and 6 or (date.wday - 2)
  local total_days = offset_to_monday - (week_offset * 7)
  return os.time(date) - (total_days * 24 * 60 * 60)
end

function M.week_commencing(week_offset)
  return os.date('%a-%d-%b-%Y', monday(week_offset))
end

function M.title(week_offset)
  return M.week_commencing(week_offset)
end

function M.path(client)
  return vim.fs.joinpath(tostring(client:vault_root()), M.dir, M.title() .. '.md')
end

function M.ensure(client)
  local path = M.path(client)
  if vim.fn.filereadable(path) == 1 then
    return path
  end

  local title = M.title()
  local note = client:create_note {
    title = title,
    id = title,
    dir = M.dir,
    template = M.template,
  }
  return tostring(note.path)
end

local function heading_level(line)
  local hashes = line:match '^(#+)%s'
  if hashes then
    return #hashes
  end
end

local function find_heading(lines, matches)
  for i, line in ipairs(lines) do
    if matches(line) then
      return i
    end
  end
end

local function insert_lines(lines, index, new_lines)
  for i = #new_lines, 1, -1 do
    table.insert(lines, index, new_lines[i])
  end
end

local function find_thoughts_heading(lines)
  return find_heading(lines, function(line)
    return line:match '^##%s+Thoughts:%s*$' or line:match '^##%s+Thoughts%s*$'
  end)
end

local function find_captures_heading(lines)
  return find_heading(lines, function(line)
    return line:match '^###%s+Captures:%s*$' or line:match '^###%s+Captures%s*$'
  end)
end

local function ensure_captures_heading(lines)
  local captures = find_captures_heading(lines)
  if captures then
    return captures
  end

  local thoughts = find_thoughts_heading(lines)
  if not thoughts then
    while #lines > 0 and lines[#lines]:match '^%s*$' do
      table.remove(lines)
    end
    if #lines > 0 then
      lines[#lines + 1] = ''
    end
    lines[#lines + 1] = '## Thoughts'
    lines[#lines + 1] = ''
    lines[#lines + 1] = '### Captures'
    return #lines
  end

  local next_heading = #lines + 1
  for i = thoughts + 1, #lines do
    local level = heading_level(lines[i])
    if level and level <= 2 then
      next_heading = i
      break
    end
  end

  while next_heading > thoughts + 1 and lines[next_heading - 1]:match '^%s*$' do
    next_heading = next_heading - 1
  end

  insert_lines(lines, next_heading, { '', '### Captures' })
  return next_heading + 1
end

local function to_bullets(capture_lines)
  local block = {}
  for _, line in ipairs(capture_lines) do
    if line:match '^%s*$' then
      block[#block + 1] = ''
    elseif line:match '^%s' or line:match '^%s*[-*+]%s' then
      block[#block + 1] = line
    else
      block[#block + 1] = '- ' .. line
    end
  end
  return block
end

--- Append capture lines as bullets under the `### Captures` heading.
--- Returns a new list of lines; the input is not modified.
function M.append_captures(lines, capture_lines)
  local working = {}
  for i, line in ipairs(lines) do
    working[i] = line
  end

  local heading = ensure_captures_heading(working)

  local next_heading = #working + 1
  for i = heading + 1, #working do
    local level = heading_level(working[i])
    if level and level <= 3 then
      next_heading = i
      break
    end
  end

  local content = {}
  for i = heading + 1, next_heading - 1 do
    content[#content + 1] = working[i]
  end
  while #content > 0 and content[1]:match '^%s*$' do
    table.remove(content, 1)
  end
  while #content > 0 and content[#content]:match '^%s*$' do
    table.remove(content)
  end
  for _, line in ipairs(to_bullets(capture_lines)) do
    content[#content + 1] = line
  end

  local updated = {}
  for i = 1, heading do
    updated[#updated + 1] = working[i]
  end
  updated[#updated + 1] = ''
  for _, line in ipairs(content) do
    updated[#updated + 1] = line
  end
  updated[#updated + 1] = ''
  for i = next_heading, #working do
    updated[#updated + 1] = working[i]
  end

  return updated
end

return M
