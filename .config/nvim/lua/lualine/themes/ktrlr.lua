local p = require("ktrlr.palette")

local function mode(color)
  return {
    a = { fg = p.accent_foreground, bg = color, gui = "bold" },
    b = { fg = color, bg = p.raised },
    c = { fg = p.muted, bg = p.chrome },
  }
end

return {
  normal = mode(p.accent),
  insert = mode(p.green),
  visual = mode(p.magenta),
  replace = mode(p.red),
  command = mode(p.cyan),
  terminal = mode(p.blue),
  inactive = {
    a = { fg = p.dim, bg = p.chrome },
    b = { fg = p.dim, bg = p.chrome },
    c = { fg = p.dim, bg = p.chrome },
  },
}
