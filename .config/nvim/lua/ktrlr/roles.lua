-- What each color means in code. Highlight groups take their color from here,
-- never from the palette, so two roles cannot end up sharing a hue by accident.
-- Roles follow ktrlr's own syntax_* tokens, except that ktrlr has no token for
-- keys: they get cyan to themselves, and constants join numbers in red.
local p = require("ktrlr.palette")

return {
  text = p.code,
  key = p.cyan,
  string = p.green,
  func = p.blue,
  type = p.yellow,
  keyword = p.magenta,
  constant = p.red,
  punctuation = p.muted,
  comment = p.dim,
}
