-- Run with `mise run nvim:test`. Guards the one thing this theme exists for:
-- keys, values and strings must not look alike in any language.
local config = vim.fn.getcwd() .. "/.config/nvim"
local site = vim.fn.stdpath("data") .. "/site"
local treesitter = vim.fn.stdpath("data") .. "/lazy/nvim-treesitter"
vim.opt.runtimepath = { config, treesitter .. "/runtime", treesitter, site, vim.env.VIMRUNTIME, config .. "/after" }
vim.cmd.runtime({ "plugin/query_predicates.lua", bang = true })
vim.cmd.colorscheme("ktrlr")

local roles = require("ktrlr.roles")
local canvas = require("ktrlr.palette").canvas
local failures = {}

local function check(ok, message, ...)
  if not ok then
    table.insert(failures, message:format(...))
  end
end

local function linear_rgb(hex)
  local rgb = {}
  for i = 2, 6, 2 do
    local v = tonumber(hex:sub(i, i + 1), 16) / 255
    table.insert(rgb, v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4)
  end
  return unpack(rgb)
end

local function oklab(hex)
  local r, g, b = linear_rgb(hex)
  local l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ^ (1 / 3)
  local m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ^ (1 / 3)
  local s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ^ (1 / 3)
  return {
    0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
  }
end

local function distance(a, b)
  local x, y = oklab(a), oklab(b)
  return math.sqrt((x[1] - y[1]) ^ 2 + (x[2] - y[2]) ^ 2 + (x[3] - y[3]) ^ 2)
end

local function contrast(a, b)
  local function luminance(hex)
    local r, g, bl = linear_rgb(hex)
    return 0.2126 * r + 0.7152 * g + 0.0722 * bl + 0.05
  end
  local x, y = luminance(a), luminance(b)
  return math.max(x, y) / math.min(x, y)
end

-- The hive theme had keys and strings 0.055 apart, which reads as one color.
local MIN_DISTANCE = 0.1
local names = vim.tbl_keys(roles)
table.sort(names)
for i, a in ipairs(names) do
  -- Comments are meant to recede, so they only need to stay legible.
  local minimum = a == "comment" and 3.5 or 4.5
  check(contrast(roles[a], canvas) >= minimum, "%s: contrast is under %.1f", a, minimum)
  for j = i + 1, #names do
    local d = distance(roles[a], roles[names[j]])
    check(d >= MIN_DISTANCE, "%s and %s look alike (%.3f)", a, names[j], d)
  end
end

local function color_at(buf, row, col)
  local fg
  for _, capture in ipairs(vim.treesitter.get_captures_at_pos(buf, row, col)) do
    local hl = vim.api.nvim_get_hl(0, { name = "@" .. capture.capture .. "." .. capture.lang, link = false })
    fg = hl.fg and ("#%06x"):format(hl.fg) or fg
  end
  return fg
end

-- Each expectation is a word in the source and the role it must have.
local cases = {
  {
    "typescript",
    'const x = { envKey: "strval", "quoted": db.member, port: 8000, url: `a${site}` };\ninterface I { field: Kind }',
    {
      envKey = "key",
      strval = "string",
      quoted = "key",
      member = "text",
      ["8000"] = "constant",
      site = "text",
      field = "key",
      Kind = "type",
    },
  },
  {
    "javascript",
    'const x = { envKey: "strval", cb: db.member, d: run() };\nclass A { field = 1 }',
    { envKey = "key", strval = "string", member = "text", run = "func", field = "key" },
  },
  {
    "go",
    'package a\ntype T struct { Field Kind }\nvar v = T{Named: "strval", Other: x.Member, C: x.Call()}\nvar m = map[string]string{"quoted": "val"}',
    {
      Field = "key",
      Kind = "type",
      Named = "key",
      strval = "string",
      Member = "text",
      Call = "func",
      quoted = "key",
      val = "string",
    },
  },
  {
    "python",
    'class A:\n    field: int = 1\nx = {"quoted": "strval"}\nf(named=x.member)',
    { field = "key", quoted = "key", strval = "string", named = "key", member = "text" },
  },
  {
    "rust",
    'struct T { field: Kind }\nfn f() { let t = T { named: x.member, s: "strval" }; x.call(); }',
    { field = "key", Kind = "type", named = "key", member = "text", strval = "string", call = "func" },
  },
  {
    "lua",
    'local t = { named = "strval", ["quoted"] = x.member }',
    { named = "key", strval = "string", quoted = "key", member = "text" },
  },
  {
    "c",
    'struct T { int field; };\nint f(void) { char *s = "strval"; return x.member; }',
    { field = "key", strval = "string", member = "text" },
  },
  { "json", '{ "quoted": "strval", "n": 42 }', { quoted = "key", strval = "string", ["42"] = "constant" } },
  { "yaml", 'named: strval\n"quoted": "val"', { named = "key", strval = "string", quoted = "key", val = "string" } },
  { "toml", '[table]\nnamed = "strval"\n"quoted" = 1', { named = "key", strval = "string", quoted = "key" } },
  { "ini", "[table]\nnamed = strval", { named = "key" } },
  {
    "hcl",
    'block "label" {\n  named = "strval"\n  m = { inner = var.member, "quoted" = "val" }\n}',
    { named = "key", strval = "string", inner = "key", member = "text", quoted = "key", val = "string" },
  },
  { "terraform", 'locals {\n  named = "strval"\n}', { named = "key", strval = "string" } },
  {
    "jsonnet",
    "{ named: 'strval', 'quoted': x.member, call(a):: a }",
    { named = "key", strval = "string", quoted = "key", member = "text", call = "func" },
  },
  { "css", "a { color: red; width: 10px }", { color = "key" } },
  { "html", '<a href="strval">b</a>', { href = "key", strval = "string" } },
}

for _, case in ipairs(cases) do
  local lang, source, expected = unpack(case)
  local buf = vim.api.nvim_create_buf(false, true)
  local lines = vim.split(source, "\n")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  local ok, err = pcall(function()
    vim.treesitter.start(buf, lang)
    vim.treesitter.get_parser(buf, lang):parse(true)
  end)
  check(ok, "%s: %s", lang, err)
  if ok then
    for word, role in pairs(expected) do
      local row, col
      for i, line in ipairs(lines) do
        local at = line:find("%f[%w]" .. word .. "%f[%W]")
        if at then
          row, col = i - 1, at - 1
          break
        end
      end
      local actual = color_at(buf, row, col) or roles.text
      check(actual == roles[role], "%s: %q should have the %s color, got %s", lang, word, role, actual)
    end
  end
end

for _, message in ipairs(failures) do
  io.stderr:write("FAIL " .. message .. "\n")
end
print(#failures == 0 and "theme ok\n" or #failures .. " failures\n")
os.exit(#failures == 0 and 0 or 1)
