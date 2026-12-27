local last ---@type vim.event.cmdatom.data?

local function replay(a)
  if a.keys and #a.keys > 0 then
    vim.api.nvim_feedkeys(a.keys, 'n', false)
  elseif a.lhs and #a.lhs > 0 then
    vim.api.nvim_feedkeys(a.lhs, 'm', false)
  end
end

vim.api.nvim_create_autocmd('CmdAtom', {
  callback = function(ev)
    -- Skip edits, and the "," mapping itself.
    if not ev.data.changed and ev.data.lhs ~= ',' then
      last = ev.data
    end
  end,
})
vim.keymap.set('n', ',', function()
  -- CmdAtom is deferred; schedule the replay, in case "," follows an action.
  vim.schedule(function()
    if last then
      replay(last)
    end
  end)
end)
