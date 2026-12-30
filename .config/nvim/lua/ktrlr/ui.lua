local p = require("ktrlr.palette")

local function tint(color, amount)
  local function channel(hex, i)
    return tonumber(hex:sub(i, i + 1), 16)
  end
  local mixed = {}
  for _, i in ipairs({ 2, 4, 6 }) do
    table.insert(mixed, math.floor(channel(color, i) * amount + channel(p.canvas, i) * (1 - amount) + 0.5))
  end
  return string.format("#%02x%02x%02x", unpack(mixed))
end

local groups = {
  Normal = { fg = p.code, bg = p.canvas },
  NormalFloat = { fg = p.code, bg = p.chrome },
  FloatBorder = { fg = p.idle, bg = p.chrome },
  FloatTitle = { fg = p.accent, bg = p.chrome, bold = true },
  WinSeparator = { fg = p.border, bold = true },
  Cursor = { fg = p.canvas, bg = p.yellow },
  CursorLine = { bg = p.popover },
  CursorColumn = { bg = p.popover },
  ColorColumn = { bg = p.popover },
  LineNr = { fg = p.idle },
  CursorLineNr = { fg = p.accent, bold = true },
  SignColumn = { fg = p.idle },
  FoldColumn = { fg = p.dim },
  Folded = { fg = p.muted, bg = p.raised },
  EndOfBuffer = { fg = p.canvas },
  NonText = { fg = p.idle },
  Whitespace = { fg = p.ring },
  SpecialKey = { fg = p.idle },
  Conceal = { fg = p.dim },
  MatchParen = { fg = p.accent, bg = p.selected, bold = true },
  Directory = { fg = p.blue },
  Title = { fg = p.accent, bold = true },

  Visual = { bg = p.selection },
  Search = { fg = p.foreground, bg = p.selection },
  IncSearch = { fg = p.accent_foreground, bg = p.accent },
  CurSearch = { link = "IncSearch" },
  Substitute = { fg = p.accent_foreground, bg = p.red },
  QuickFixLine = { bg = p.selected, bold = true },

  -- Selected rows are grey, as in ktrlr: amber over a dark popup reads as brown.
  Pmenu = { fg = p.code, bg = p.popover },
  PmenuSel = { bg = p.selected },
  PmenuMatch = { fg = p.accent, bold = true },
  PmenuMatchSel = { fg = p.accent, bold = true },
  PmenuSbar = { bg = p.raised },
  PmenuThumb = { bg = p.idle },
  WildMenu = { link = "PmenuSel" },

  StatusLine = { fg = p.muted, bg = p.chrome },
  StatusLineNC = { fg = p.idle, bg = p.chrome },
  WinBar = { fg = p.muted, bg = p.canvas },
  WinBarNC = { fg = p.idle, bg = p.canvas },
  TabLine = { fg = p.muted, bg = p.chrome },
  TabLineFill = { bg = p.chrome },
  TabLineSel = { fg = p.foreground, bg = p.canvas, bold = true },

  MsgArea = { fg = p.muted },
  ModeMsg = { fg = p.muted, bold = true },
  MoreMsg = { fg = p.blue },
  Question = { fg = p.blue },
  ErrorMsg = { fg = p.red },
  WarningMsg = { fg = p.blocked },

  DiffAdd = { bg = tint(p.green, 0.18) },
  DiffChange = { bg = tint(p.blue, 0.12) },
  DiffDelete = { bg = tint(p.red, 0.18) },
  DiffText = { bg = tint(p.blue, 0.32) },

  LspReferenceText = { bg = p.selected },
  LspReferenceRead = { bg = p.selected },
  LspReferenceWrite = { bg = p.selected },
  LspSignatureActiveParameter = { fg = p.accent, bold = true },
  LspInlayHint = { fg = p.dim, bg = p.chrome },
  LspCodeLens = { fg = p.dim },

  DiagnosticUnnecessary = { fg = p.dim },
  DiagnosticDeprecated = { strikethrough = true, sp = p.dim },

  SpellBad = { undercurl = true, sp = p.red },
  SpellCap = { undercurl = true, sp = p.blocked },
  SpellLocal = { undercurl = true, sp = p.blue },
  SpellRare = { undercurl = true, sp = p.magenta },

  GitSignsAdd = { fg = p.green },
  GitSignsChange = { fg = p.blue },
  GitSignsDelete = { fg = p.red },

  BlinkCmpLabelMatch = { link = "PmenuMatch" },
  BlinkCmpMenuBorder = { link = "FloatBorder" },
  BlinkCmpDocBorder = { link = "FloatBorder" },
  BlinkCmpSignatureHelpBorder = { link = "FloatBorder" },
  BlinkCmpKind = { fg = p.muted },

  SnacksPickerMatch = { fg = p.accent, bold = true },
  SnacksPickerDir = { fg = p.dim },
  SnacksPickerListCursorLine = { bg = p.selected },
  SnacksPickerInputBorder = { link = "FloatBorder" },
  SnacksInputBorder = { fg = p.idle },
  SnacksInputTitle = { fg = p.accent, bold = true },
  SnacksInputIcon = { fg = p.accent },

  NoiceCmdlinePopupBorder = { fg = p.idle },
  NoiceCmdlinePopupTitle = { fg = p.accent, bold = true },
  NoiceCmdlineIcon = { fg = p.accent },

  WhichKey = { fg = p.accent },
  WhichKeyGroup = { fg = p.blue },
  WhichKeyDesc = { fg = p.code },
  WhichKeySeparator = { fg = p.dim },

  TreesitterContext = { bg = p.raised },
  TreesitterContextLineNumber = { fg = p.dim, bg = p.raised },
  BufferLineIndicatorSelected = { fg = p.accent },

  DapBreak = { fg = p.red },
  DapStop = { fg = p.accent },
  DapStoppedLine = { bg = tint(p.accent, 0.12) },
}

local severities = { Error = p.red, Warn = p.blocked, Info = p.blue, Hint = p.cyan, Ok = p.green }
for severity, color in pairs(severities) do
  groups["Diagnostic" .. severity] = { fg = color }
  groups["DiagnosticVirtualText" .. severity] = { fg = color, bg = tint(color, 0.1) }
  groups["DiagnosticUnderline" .. severity] = { undercurl = true, sp = color }
end

local symbol_kinds = {
  ["@property"] = { "Field", "Property", "Key" },
  ["@function"] = { "Function", "Method" },
  ["@type"] = { "Class", "Struct", "Interface", "Enum", "TypeParameter", "Constructor" },
  ["@constant"] = { "Constant", "EnumMember", "Value", "Unit", "Number", "Boolean" },
  ["@keyword"] = { "Keyword", "Operator" },
  ["@string"] = { "String", "Text" },
  ["@variable"] = { "Variable" },
}
for group, kinds in pairs(symbol_kinds) do
  for _, kind in ipairs(kinds) do
    groups["BlinkCmpKind" .. kind] = { link = group }
    groups["SnacksPickerIcon" .. kind] = { link = group }
  end
end

return groups
