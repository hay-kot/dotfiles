local p = require("ktrlr.palette")
local r = require("ktrlr.roles")

local text = { fg = r.text }
local key = { fg = r.key }
local str = { fg = r.string }
local func = { fg = r.func }
local type = { fg = r.type }
local keyword = { fg = r.keyword }
local constant = { fg = r.constant }
local punctuation = { fg = r.punctuation }
local comment = { fg = r.comment }
-- Only appears inside strings, where the type color cannot be misread.
local escape = { fg = r.type }

-- Let treesitter color the token. Language servers report one "property" type
-- for both a key and a field access, which would undo the split in after/queries.
local defer = {}

return {
  -- Vim's own groups. Neovim links most treesitter captures and semantic tokens
  -- to these, and languages without a parser use them directly.
  Comment = comment,
  String = str,
  Character = str,
  Constant = constant,
  Number = constant,
  Float = constant,
  Boolean = constant,
  Identifier = text,
  Function = func,
  Statement = keyword,
  Keyword = keyword,
  Conditional = keyword,
  Repeat = keyword,
  Label = keyword,
  Exception = keyword,
  Operator = punctuation,
  PreProc = keyword,
  Type = type,
  StorageClass = keyword,
  Structure = keyword,
  Typedef = type,
  Special = escape,
  Tag = constant,
  Delimiter = punctuation,
  Debug = escape,
  Underlined = { fg = p.bright_blue, underline = true },
  Todo = { fg = p.accent, bold = true },
  Error = { fg = p.red },
  Added = { fg = p.green },
  Changed = { fg = p.blue },
  Removed = { fg = p.red },
  dosIniLabel = key,

  -- @property is a key or a declared field. @variable.member is a read of one.
  -- Not every grammar draws that line; after/queries/ fixes the ones that don't.
  ["@property"] = key,
  ["@variable.member"] = text,
  ["@tag.attribute"] = key,

  ["@variable"] = text,
  ["@variable.builtin"] = keyword,
  ["@variable.parameter"] = text,
  ["@variable.parameter.builtin"] = text,
  ["@module"] = text,
  ["@module.builtin"] = text,
  ["@constant"] = constant,
  ["@constant.builtin"] = constant,
  ["@constant.macro"] = constant,
  ["@function"] = func,
  ["@function.builtin"] = func,
  ["@function.macro"] = func,
  ["@constructor"] = type,
  -- Lua's grammar uses @constructor for the braces of a table.
  ["@constructor.lua"] = punctuation,
  ["@type"] = type,
  ["@type.builtin"] = type,
  ["@attribute"] = type,
  ["@attribute.builtin"] = type,
  ["@operator"] = punctuation,
  ["@punctuation"] = punctuation,
  ["@punctuation.special"] = escape,
  ["@tag"] = constant,
  ["@tag.builtin"] = constant,
  ["@tag.delimiter"] = punctuation,

  ["@string"] = str,
  ["@string.documentation"] = comment,
  ["@string.escape"] = escape,
  ["@string.regexp"] = escape,
  ["@string.special"] = escape,
  ["@string.special.path"] = str,
  ["@string.special.symbol"] = str,
  ["@string.special.url"] = { fg = r.string, underline = true },

  ["@comment.error"] = { fg = p.red, bold = true },
  ["@comment.warning"] = { fg = p.blocked, bold = true },
  ["@comment.todo"] = { fg = p.accent, bold = true },
  ["@comment.note"] = { fg = p.blue, bold = true },

  ["@markup.heading"] = { fg = p.accent, bold = true },
  ["@markup.heading.2"] = { fg = r.func, bold = true },
  ["@markup.heading.3"] = { fg = r.key, bold = true },
  ["@markup.heading.4"] = { fg = r.keyword, bold = true },
  ["@markup.heading.5"] = { fg = r.text, bold = true },
  ["@markup.heading.6"] = { fg = r.punctuation, bold = true },
  ["@markup.strong"] = { fg = p.foreground, bold = true },
  ["@markup.italic"] = { italic = true },
  ["@markup.strikethrough"] = { strikethrough = true },
  ["@markup.quote"] = punctuation,
  ["@markup.raw"] = str,
  ["@markup.raw.block"] = text,
  ["@markup.math"] = constant,
  ["@markup.link"] = punctuation,
  ["@markup.link.label"] = { fg = p.bright_blue },
  ["@markup.link.url"] = { fg = p.bright_blue, underline = true },
  ["@markup.list"] = { fg = p.accent },
  ["@markup.list.checked"] = { fg = p.green },
  ["@markup.list.unchecked"] = punctuation,

  ["@lsp.type.property"] = defer,
  ["@lsp.type.variable"] = defer,
  ["@lsp.type.string"] = defer,
}
