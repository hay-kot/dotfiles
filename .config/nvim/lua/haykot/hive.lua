-- ktrlr's "hive" theme as a tokyonight style. Values come from the HIVE
-- palette in ktrlr's src/settings.rs; update them by hand when that changes.
local M = {}

M.chrome = {
  canvas = "#101318",
  chrome = "#151922",
  popover = "#1b2029",
  raised = "#232a36",
  hover = "#303948",
  border = "#232936",
  ring = "#414d5e",
  foreground = "#e9edf4",
  muted = "#a6b0c0",
  dim = "#7a8698",
  idle = "#55606f",
  accent = "#f5b23f",
  selection = "#604b26",
  terminal_fg = "#c4c8cf",
  blocked = "#f0705f",
}

M.ansi = {
  black = "#1b2029",
  red = "#ef7183",
  green = "#8fd67f",
  yellow = "#e6b45a",
  blue = "#6ba8f0",
  magenta = "#b98ef0",
  cyan = "#5fc8de",
  white = "#b8c1cf",
  bright_black = "#55606f",
  bright_red = "#ff8b9b",
  bright_green = "#a6e695",
  bright_yellow = "#f5c973",
  bright_blue = "#86bcff",
  bright_magenta = "#cba6ff",
  bright_cyan = "#7adcf0",
  bright_white = "#e9edf4",
}

local c, a = M.chrome, M.ansi

---@type Palette
M.palette = {
  bg = c.canvas,
  bg_dark = c.chrome,
  bg_dark1 = c.canvas,
  bg_highlight = c.popover,
  fg = c.terminal_fg,
  fg_dark = c.muted,
  fg_gutter = c.ring,
  comment = c.dim,
  dark3 = c.idle,
  dark5 = c.dim,
  terminal_black = a.bright_black,
  blue = a.blue,
  blue0 = c.hover,
  blue1 = a.cyan,
  blue2 = a.cyan,
  blue5 = a.bright_cyan,
  blue6 = a.bright_cyan,
  blue7 = c.raised,
  cyan = a.cyan,
  green = a.green,
  green1 = a.bright_green,
  green2 = a.cyan,
  magenta = a.magenta,
  magenta2 = a.bright_red,
  purple = a.bright_magenta,
  red = a.red,
  red1 = c.blocked,
  orange = c.accent,
  yellow = a.yellow,
  teal = a.cyan,
  git = {
    add = a.green,
    change = a.blue,
    delete = a.red,
  },
}

-- tokyonight derives these from the palette; pin them to ktrlr's own
-- chrome so selection, borders and popups look the same in both.
function M.on_colors(colors)
  colors.black = a.black
  colors.bg_visual = c.selection
  colors.bg_search = c.selection
  colors.border = c.border
  colors.border_highlight = c.ring
  colors.bg_popup = c.popover
  colors.terminal.black = a.black
  colors.terminal.white = a.white
  colors.terminal.white_bright = a.bright_white
end

function M.on_highlights(hl, colors)
  hl.CursorLineNr = { fg = c.accent, bold = true }
  hl.IncSearch = { bg = c.accent, fg = c.canvas }
  hl.CurSearch = hl.IncSearch
  hl.PmenuSel = { bg = c.hover }
  hl.WinSeparator = { fg = c.border, bold = true }
  -- Config keys default to bright_green, too close to the green of string
  -- values. Scoped to config languages so code keeps its property color.
  for _, group in ipairs({
    "@property.yaml",
    "@property.toml",
    "@property.json",
    "@property.ini",
    "@variable.member.hcl",
    "@variable.member.terraform",
    "dosIniLabel",
  }) do
    hl[group] = { fg = colors.blue }
  end
end

function M.setup()
  -- A function, not the table: tokyonight writes derived colors into
  -- whatever it gets, so each load needs a fresh copy.
  require("tokyonight.colors").styles.hive = function()
    return vim.deepcopy(M.palette)
  end
  require("tokyonight").setup({
    style = "hive",
    on_colors = M.on_colors,
    on_highlights = M.on_highlights,
  })
  vim.cmd.colorscheme("tokyonight-hive")
end

return M
