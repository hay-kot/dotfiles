-- stylua: ignore start
local options = {
  backup = false,                          -- creates a backup file
  clipboard = "unnamedplus",               -- allows neovim to access the system clipboard
  conceallevel = 0,                        -- so that `` is visible in markdown files
  fileencoding = "utf-8",                  -- the encoding written to a file
  ignorecase = true,                       -- ignore case in search patterns
  mouse = "a",                             -- allow the mouse to be used in neovim
  pumheight = 10,                          -- pop up menu height
  showmode = false,                        -- we don't need to see things like -- INSERT -- anymore
  showtabline = 2,                         -- always show tabs
  smartcase = true,                        -- smart case
  smartindent = true,                      -- make indenting smarter again
  splitbelow = true,                       -- force all horizontal splits to go below current window
  splitright = true,                       -- force all vertical splits to go to the right of current window
  swapfile = false,                        -- creates a swapfile
  termguicolors = true,                    -- set term gui colors (most terminals support this)
  undofile = true,                         -- enable persistent undo
  updatetime = 500,                        -- faster completion (4000ms default)
  writebackup = false,                     -- if a file is being edited by another program (or was written to file while editing with another program), it is not allowed to be edited
  expandtab = true,                        -- convert tabs to spaces
  shiftwidth = 2,                          -- the number of spaces inserted for each indentation
  tabstop = 2,                             -- insert 2 spaces for a tab
  cursorline = true,                       -- highlight the current line
  number = true,                           -- set numbered lines
  relativenumber = false,                  -- set relative numbered lines
  numberwidth = 4,                         -- set number column width to 2 {default 4}
  signcolumn = "yes",                      -- always show the sign column, otherwise it would shift the text each time
  wrap = false,                            -- display lines as one long line
  scrolloff = 8,                           -- is one of my fav
  sidescrolloff = 8,
  hlsearch = false,
  incsearch = true,
  colorcolumn = "100",
}
-- stylua: ignore end
--

vim.opt.shortmess:append("c")

for k, v in pairs(options) do
  vim.opt[k] = v
end

vim.opt.whichwrap:append("<,>,[,],h,l")
vim.g.html_no_rendering = 1

local group = vim.api.nvim_create_augroup("haykot_options", { clear = true })

vim.api.nvim_create_autocmd("FileType", {
  group = group,
  pattern = { "css", "scss", "less", "html", "yaml" },
  callback = function()
    vim.opt_local.iskeyword:append("-")
  end,
})

-- :match is per window, so every window needs its own trailing-whitespace match.
vim.api.nvim_create_autocmd({ "BufWinEnter", "WinNew" }, {
  group = group,
  callback = function()
    if vim.w.trailing_ws_match then
      pcall(vim.fn.matchdelete, vim.w.trailing_ws_match)
      vim.w.trailing_ws_match = nil
    end
    if vim.bo.buftype == "" then
      vim.w.trailing_ws_match = vim.fn.matchadd("ErrorMsg", [[\s\+$]])
    end
  end,
})
