local M = {}

local ansi = { "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white" }

function M.load()
  vim.cmd.highlight("clear")
  vim.o.background = "dark"
  vim.o.termguicolors = true
  vim.g.colors_name = "ktrlr"

  for _, groups in ipairs({ require("ktrlr.ui"), require("ktrlr.syntax") }) do
    for name, attributes in pairs(groups) do
      vim.api.nvim_set_hl(0, name, attributes)
    end
  end

  local palette = require("ktrlr.palette")
  for i, name in ipairs(ansi) do
    vim.g["terminal_color_" .. i - 1] = palette[name]
    vim.g["terminal_color_" .. i + 7] = palette["bright_" .. name]
  end
end

return M
