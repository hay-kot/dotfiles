local function is_file_buffer(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  return name ~= "" and vim.fn.filereadable(name) == 1
end

-- Copies paths as Claude Code @-mentions, relative to the cwd.
local function copy_as_mentions(bufnrs)
  local mentions = {}
  for _, bufnr in ipairs(bufnrs) do
    if is_file_buffer(bufnr) then
      table.insert(mentions, "@" .. vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ":."))
    end
  end
  table.sort(mentions)

  if #mentions == 0 then
    vim.notify("No file buffers to copy", vim.log.levels.WARN)
    return
  end

  local content = table.concat(mentions, ", ")
  vim.fn.setreg("+", content)
  vim.fn.setreg('"', content)
  vim.notify(("Copied %d path(s): %s"):format(#mentions, content))
end

vim.api.nvim_create_user_command("ClaudeFiles", function()
  local listed = vim.tbl_filter(function(bufnr)
    return vim.bo[bufnr].buflisted
  end, vim.api.nvim_list_bufs())
  copy_as_mentions(listed)
end, {
  desc = "Copy open buffer file paths with @<filepath> syntax to clipboard for Claude Code",
})

vim.api.nvim_create_user_command("ClaudeFile", function()
  copy_as_mentions({ vim.api.nvim_get_current_buf() })
end, {
  desc = "Copy active buffer file path with @<filepath> syntax to clipboard for Claude Code",
})
